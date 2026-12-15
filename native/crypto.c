#define _POSIX_C_SOURCE 200809L
#include <lean/lean.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

/* Public libsodium.so.23 ABI. Only the runtime library is required. */
typedef unsigned char byte;
extern int sodium_init(void);
extern void sodium_memzero(void *, size_t);
extern void randombytes_buf(void *, size_t);
extern size_t sodium_base64_encoded_len(size_t, int);
extern char *sodium_bin2base64(char *, size_t, const byte *, size_t, int);
extern int sodium_base642bin(byte *, size_t, const char *, size_t, const char *,
                            size_t *, const char **, int);
extern int crypto_hash_sha256(byte *, const byte *, unsigned long long);
extern int crypto_core_ed25519_is_valid_point(const byte *);
extern int crypto_sign_ed25519_seed_keypair(byte *, byte *, const byte *);
extern int crypto_sign_ed25519_detached(byte *, unsigned long long *, const byte *,
                                       unsigned long long, const byte *);
extern int crypto_sign_ed25519_verify_detached(const byte *, const byte *,
                                              unsigned long long, const byte *);
enum { URLSAFE_NO_PADDING = 7, MAX_BODY = 1024 * 1024 };

static size_t nbytes(b_lean_obj_arg s) { return lean_string_size(s) - 1; }
static const byte *bytes(b_lean_obj_arg s) { return (const byte *)lean_string_cstr(s); }

static lean_obj_res some(lean_obj_arg x) {
    lean_obj_res r = lean_alloc_ctor(1, 1, 0);
    lean_ctor_set(r, 0, x);
    return r;
}

static lean_obj_res b64(const byte *in, size_t n) {
    size_t size = sodium_base64_encoded_len(n, URLSAFE_NO_PADDING);
    lean_obj_res s = lean_alloc_string(size, size, size - 1);
    sodium_bin2base64(lean_to_string(s)->m_data, size, in, n, URLSAFE_NO_PADDING);
    return s;
}

static size_t decoded_size(size_t n) { return n / 4 * 3 + (n % 4) * 3 / 4; }

/* No ignored bytes, no padding, no trailing junk, and zero unused bits. */
static bool unpack(b_lean_obj_arg s, byte *out, size_t size) {
    size_t n = nbytes(s), used;
    const char *p = lean_string_cstr(s), *end;
    return n % 4 != 1 && decoded_size(n) == size &&
        sodium_base642bin(out, size, p, n, NULL, &used, &end, URLSAFE_NO_PADDING) == 0 &&
        end == p + n && used == size;
}

LEAN_EXPORT lean_obj_res agentid_encode(b_lean_obj_arg s) {
    return b64(bytes(s), nbytes(s));
}

static lean_obj_res unpack_bytes(b_lean_obj_arg s) {
    size_t size = decoded_size(nbytes(s));
    lean_obj_res r = lean_alloc_sarray(1, size, size);
    if (unpack(s, lean_sarray_cptr(r), size)) return r;
    lean_dec(r);
    return NULL;
}

LEAN_EXPORT lean_obj_res agentid_decode_bytes(b_lean_obj_arg s) {
    lean_obj_res r = unpack_bytes(s);
    return r ? some(r) : lean_box(0);
}

static lean_obj_res digest(const byte *p, size_t n) {
    byte buf[32];
    crypto_hash_sha256(buf, p, n);
    return b64(buf, sizeof buf);
}

LEAN_EXPORT lean_obj_res agentid_sha(b_lean_obj_arg s) {
    return digest(bytes(s), nbytes(s));
}

LEAN_EXPORT lean_obj_res agentid_sha_body(b_lean_obj_arg s) {
    if (decoded_size(nbytes(s)) > MAX_BODY) return lean_box(0);
    lean_obj_res body = unpack_bytes(s);
    if (!body) return lean_box(0);
    lean_obj_res hash = digest(lean_sarray_cptr(body), lean_sarray_size(body));
    lean_dec(body);
    return some(hash);
}

static bool point(b_lean_obj_arg x, byte pk[32]) {
    return sodium_init() >= 0 && unpack(x, pk, 32) && crypto_core_ed25519_is_valid_point(pk) == 1;
}

LEAN_EXPORT uint8_t agentid_valid_key(b_lean_obj_arg x) {
    byte pk[32];
    return point(x, pk);
}

LEAN_EXPORT uint8_t agentid_verify_sig(b_lean_obj_arg x, b_lean_obj_arg message,
                                       b_lean_obj_arg sig) {
    byte pk[32], raw[64];
    return point(x, pk) && unpack(sig, raw, sizeof raw) &&
        crypto_sign_ed25519_verify_detached(raw, bytes(message), nbytes(message), pk) == 0;
}

static lean_obj_res failure(const char *msg) {
    return lean_io_result_mk_error(lean_mk_io_user_error(lean_mk_string(msg)));
}

LEAN_EXPORT lean_obj_res agentid_fresh(void) {
    if (sodium_init() < 0) return failure("random generator unavailable");
    byte nonce[32];
    randombytes_buf(nonce, sizeof nonce);
    return lean_io_result_mk_ok(b64(nonce, sizeof nonce));
}

/* Pin the private parent directory while opening the seed. Never follow a
   symlink at either the parent directory or the key filename. */
static int open_parent(char *path, const char **name) {
    char *slash = strrchr(path, '/');
    *name = slash ? slash + 1 : path;
    if (!**name || !strcmp(*name, ".") || !strcmp(*name, "..")) return -1;
    while (slash && slash > path && slash[-1] == '/') --slash;
    if (slash) *slash = 0;
    const char *dir = !slash ? "." : slash == path ? "/" : path;
    int fd = open(dir, O_RDONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW);
    if (fd < 0) return -1;
    struct stat st;
    if (fstat(fd, &st) == 0 && st.st_uid == geteuid() && !(st.st_mode & 0077)) return fd;
    close(fd);
    return -1;
}

static bool seed_file(b_lean_obj_arg path, byte seed[32], bool create) {
    if (memchr(bytes(path), 0, nbytes(path))) return false;
    char *copy = strdup(lean_string_cstr(path));
    if (!copy) return false;
    const char *name;
    int dir = open_parent(copy, &name);
    bool ok = false;
    if (dir >= 0) {
        int flags = create ? O_WRONLY | O_CREAT | O_EXCL : O_RDONLY | O_NONBLOCK;
        int fd = openat(dir, name, flags | O_NOFOLLOW | O_CLOEXEC, 0600);
        if (fd >= 0) {
            struct stat st;
            ok = fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_uid == geteuid() &&
                 st.st_nlink == 1 && (st.st_mode & 07777) == 0600;
            if (create) {
                ok = ok && write(fd, seed, 32) == 32 && fsync(fd) == 0;
            } else {
                ok = ok && st.st_size == 32 && read(fd, seed, 32) == 32;
            }
            if (close(fd) != 0) ok = false;
            if (create && !ok) unlinkat(dir, name, 0);
        }
        close(dir);
    }
    free(copy);
    return ok;
}

static lean_obj_res with_key(b_lean_obj_arg path, b_lean_obj_arg message, bool create) {
    if (sodium_init() < 0) return failure("Ed25519 unavailable");
    byte seed[32], pk[32], sk[64], sig[64];
    if (create) randombytes_buf(seed, sizeof seed);
    bool ok = seed_file(path, seed, create) && crypto_sign_ed25519_seed_keypair(pk, sk, seed) == 0;
    sodium_memzero(seed, sizeof seed);
    if (ok && message)
        ok = crypto_sign_ed25519_detached(sig, NULL, bytes(message), nbytes(message), sk) == 0;
    sodium_memzero(sk, sizeof sk);
    if (!ok) return failure(create ? "cannot create key in private directory" :
                                      "cannot read private key or perform Ed25519 operation");
    return lean_io_result_mk_ok(message ? b64(sig, sizeof sig) : b64(pk, sizeof pk));
}

LEAN_EXPORT lean_obj_res agentid_create_key(b_lean_obj_arg path) {
    return with_key(path, NULL, true);
}

LEAN_EXPORT lean_obj_res agentid_public_key(b_lean_obj_arg path) {
    return with_key(path, NULL, false);
}

LEAN_EXPORT lean_obj_res agentid_sign(b_lean_obj_arg path, b_lean_obj_arg message) {
    return with_key(path, message, false);
}
