/* Native SQLite storage for AgentId.Storage, Lean 4.37 on Linux. */
#define _GNU_SOURCE
#include <lean/lean.h>
#include <fcntl.h>
#include <inttypes.h>
#include <limits.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

/* Public SQLite 3 ABI subset. Only libsqlite3.so.0 is needed at runtime. */
typedef struct sqlite3 sqlite3;
typedef struct sqlite3_stmt sqlite3_stmt;
typedef int (*row_fn)(void *, int, char **, char **);
extern int sqlite3_open_v2(const char *, sqlite3 **, int, const char *);
extern int sqlite3_close_v2(sqlite3 *);
extern int sqlite3_exec(sqlite3 *, const char *, row_fn, void *, char **);
extern int sqlite3_busy_timeout(sqlite3 *, int);
extern int sqlite3_get_autocommit(sqlite3 *);
extern int sqlite3_prepare_v2(sqlite3 *, const char *, int, sqlite3_stmt **, const char **);
extern int sqlite3_bind_text(sqlite3_stmt *, int, const char *, int, void (*)(void *));
extern int sqlite3_step(sqlite3_stmt *);
extern int sqlite3_finalize(sqlite3_stmt *);
extern const unsigned char *sqlite3_column_text(sqlite3_stmt *, int);
extern int sqlite3_column_bytes(sqlite3_stmt *, int);
extern long long sqlite3_column_int64(sqlite3_stmt *, int);

enum { SQLITE_OK = 0, SQLITE_ROW = 100, SQLITE_DONE = 101,
       SQLITE_OPEN_READWRITE = 2, SQLITE_OPEN_NOFOLLOW = 0x01000000 };

/* Fixed-width decimal TEXT preserves ordering over the entire UInt64 range. */
static const char schema[] = "CREATE TABLE agentid_ledger("
    "k TEXT PRIMARY KEY, v TEXT NOT NULL, expires TEXT) STRICT, WITHOUT ROWID";
/* Pruning a nonce must not walk all retained audit records. */
static const char expiry_index[] = "CREATE INDEX agentid_expiry ON agentid_ledger(expires)"
    " WHERE expires IS NOT NULL";

typedef struct {
    pthread_mutex_t mutex;
    sqlite3 *db;
    bool failed;
} ledger;

static lean_obj_res error(void) {
    return lean_io_result_mk_error(lean_mk_io_user_error(
        lean_mk_string("Cannot use private agent ledger")));
}

static lean_obj_res unit(void) {
    return lean_io_result_mk_ok(lean_box(0));
}

static bool exec_sql(sqlite3 *db, const char *sql) {
    return sqlite3_exec(db, sql, NULL, NULL, NULL) == SQLITE_OK;
}

static void destroy(void *data) {
    ledger *l = data;
    /* SQLite rolls back an unfinished transaction when the connection closes. */
    if (l->db) sqlite3_close_v2(l->db);
    pthread_mutex_destroy(&l->mutex);
    free(l);
}

static void visit(void *data, b_lean_obj_arg fn) { (void)data; (void)fn; }
static pthread_once_t once = PTHREAD_ONCE_INIT;
static lean_external_class *ledger_class;

static void register_class(void) {
    ledger_class = lean_register_external_class(destroy, visit);
}

/* Avoid opening an extra fd to an existing SQLite file. Closing it could
   release another connection's POSIX locks in this process. */
static bool private_path(const char *name, bool create) {
    if (!*name || !strncmp(name, "file:", 5) || !strcmp(name, ":memory:"))
        return false;
    const char *slash = strrchr(name, '/');
    const char *leaf = slash ? slash + 1 : name;
    char *parent = slash ? strndup(name, slash == name ? 1 : (size_t)(slash - name))
                         : strdup(".");
    if (!parent) return false;
    int dir = open(parent, O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW | O_RDONLY);
    free(parent);
    if (dir < 0) return false;
    struct stat st;
    bool ok = fstat(dir, &st) == 0 && st.st_uid == geteuid() && !(st.st_mode & 0077);
    if (ok && create) {
        int fd = openat(dir, leaf, O_CLOEXEC | O_NOFOLLOW | O_CREAT | O_EXCL | O_RDWR, 0600);
        ok = fd >= 0 && close(fd) == 0;
    }
    ok = ok && fstatat(dir, leaf, &st, AT_SYMLINK_NOFOLLOW) == 0 && S_ISREG(st.st_mode)
         && st.st_uid == geteuid() && st.st_nlink == 1 && (st.st_mode & 07777) == 0600;
    close(dir);
    return ok;
}

static bool valid_schema(sqlite3 *db) {
    sqlite3_stmt *stmt = NULL;
    const char sql[] = "SELECT sql FROM sqlite_schema WHERE name NOT LIKE 'sqlite_%' ORDER BY type DESC";
    if (sqlite3_prepare_v2(db, sql, -1, &stmt, NULL) != SQLITE_OK) return false;
    bool ok = sqlite3_step(stmt) == SQLITE_ROW;
    const unsigned char *text = ok ? sqlite3_column_text(stmt, 0) : NULL;
    ok = text && !strcmp((const char *)text, schema);
    if (ok && sqlite3_step(stmt) == SQLITE_ROW) {
        text = sqlite3_column_text(stmt, 0);
        ok = text && !strcmp((const char *)text, expiry_index) && sqlite3_step(stmt) == SQLITE_DONE;
    } else ok = false;
    return sqlite3_finalize(stmt) == SQLITE_OK && ok;
}

lean_obj_res agentid_begin(b_lean_obj_arg path, uint8_t create) {
    const char *name = lean_string_cstr(path);
    if (strlen(name) != lean_string_size(path) - 1 || !private_path(name, create))
        return error();
    pthread_once(&once, register_class);
    ledger *l = calloc(1, sizeof(*l));
    if (!l || pthread_mutex_init(&l->mutex, NULL)) {
        free(l);
        return error();
    }
    int flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW;
    if (sqlite3_open_v2(name, &l->db, flags, NULL) != SQLITE_OK ||
        sqlite3_busy_timeout(l->db, 3000) != SQLITE_OK ||
        !exec_sql(l->db, "PRAGMA trusted_schema=OFF; PRAGMA synchronous=FULL; BEGIN IMMEDIATE") ||
        !(create ? exec_sql(l->db, schema) && exec_sql(l->db, expiry_index) : valid_schema(l->db))) {
        destroy(l);
        return error();
    }
    return lean_io_result_mk_ok(lean_alloc_external(ledger_class, l));
}

lean_obj_res agentid_end(b_lean_obj_arg store, uint8_t commit) {
    ledger *l = lean_get_external_data(store);
    pthread_mutex_lock(&l->mutex);
    sqlite3 *db = l->db;
    l->db = NULL;
    bool ok = db && !sqlite3_get_autocommit(db);
    if (ok && commit) ok = !l->failed && exec_sql(db, "COMMIT");
    if (db && (!commit || !ok) && !sqlite3_get_autocommit(db))
        ok = exec_sql(db, "ROLLBACK") && ok;
    if (db && sqlite3_close_v2(db) != SQLITE_OK) ok = false;
    pthread_mutex_unlock(&l->mutex);
    return ok ? unit() : error();
}

/* Lean borrows the arguments until return. SQLite finishes reading all
   bound text when the statement is finalized, before that lifetime ends. */
static bool bind_text(sqlite3_stmt *stmt, int idx, b_lean_obj_arg value) {
    size_t n = lean_string_size(value) - 1;
    return n <= INT_MAX &&
        sqlite3_bind_text(stmt, idx, lean_string_cstr(value), (int)n, NULL) == SQLITE_OK;
}

enum op { READ_VALUE, WRITE_VALUE, ERASE, EXPIRING, PRUNE, PENDING };
static const char *const query[] = {
    [READ_VALUE] = "SELECT v FROM agentid_ledger WHERE k=?1",
    [WRITE_VALUE] = "INSERT OR REPLACE INTO agentid_ledger VALUES (?1,?2,NULL)",
    [ERASE] = "DELETE FROM agentid_ledger WHERE k=?1",
    [EXPIRING] = "INSERT OR REPLACE INTO agentid_ledger VALUES (?1,?2,?3)",
    [PRUNE] = "DELETE FROM agentid_ledger WHERE expires<=?1",
    [PENDING] = "SELECT count(*) FROM agentid_ledger WHERE expires IS NOT NULL AND k GLOB 'nonce:*'"
};

static lean_object *result(sqlite3_stmt *stmt, enum op op) {
    int rc = sqlite3_step(stmt);
    if (rc == SQLITE_DONE && op != PENDING) return lean_box(0); /* Unit or none */
    if (rc != SQLITE_ROW) return NULL;
    if (op == PENDING) return lean_box_uint64((uint64_t)sqlite3_column_int64(stmt, 0));
    if (op != READ_VALUE) return NULL;
    const char *value = (const char *)sqlite3_column_text(stmt, 0);
    if (!value) return NULL;
    size_t n = (size_t)sqlite3_column_bytes(stmt, 0);
    lean_object *text = lean_mk_string_from_bytes(value, n);
    if (lean_string_size(text) != n + 1 || memcmp(lean_string_cstr(text), value, n)) {
        lean_dec(text);
        return NULL;
    }
    lean_object *some = lean_alloc_ctor(1, 1, 0);
    lean_ctor_set(some, 0, text);
    return some;
}

static lean_obj_res run(b_lean_obj_arg store, enum op op, b_lean_obj_arg key,
                        b_lean_obj_arg value, uint64_t expiry) {
    ledger *l = lean_get_external_data(store);
    pthread_mutex_lock(&l->mutex);
    sqlite3_stmt *stmt = NULL;
    bool ok = l->db && !l->failed && !sqlite3_get_autocommit(l->db) &&
        sqlite3_prepare_v2(l->db, query[op], -1, &stmt, NULL) == SQLITE_OK &&
        (!key || bind_text(stmt, 1, key)) && (!value || bind_text(stmt, 2, value));
    char time[21];
    if (ok && (op == EXPIRING || op == PRUNE)) {
        ok = snprintf(time, sizeof time, "%020" PRIu64, expiry) == 20 &&
            sqlite3_bind_text(stmt, op == PRUNE ? 1 : 3, time, 20, NULL) == SQLITE_OK;
    }
    lean_object *out = ok ? result(stmt, op) : NULL;
    if (sqlite3_finalize(stmt) != SQLITE_OK && out) {
        lean_dec(out);
        out = NULL;
    }
    if (!out) l->failed = true;
    pthread_mutex_unlock(&l->mutex);
    return out ? lean_io_result_mk_ok(out) : error();
}

lean_obj_res agentid_read(b_lean_obj_arg s, b_lean_obj_arg k) {
    return run(s, READ_VALUE, k, NULL, 0);
}
lean_obj_res agentid_write(b_lean_obj_arg s, b_lean_obj_arg k, b_lean_obj_arg v) {
    return run(s, WRITE_VALUE, k, v, 0);
}
lean_obj_res agentid_erase(b_lean_obj_arg s, b_lean_obj_arg k) {
    return run(s, ERASE, k, NULL, 0);
}
lean_obj_res agentid_expiring(b_lean_obj_arg s, b_lean_obj_arg k, b_lean_obj_arg v, uint64_t t) {
    return run(s, EXPIRING, k, v, t);
}
lean_obj_res agentid_prune(b_lean_obj_arg s, uint64_t t) {
    return run(s, PRUNE, NULL, NULL, t);
}
lean_obj_res agentid_pending(b_lean_obj_arg s) {
    return run(s, PENDING, NULL, NULL, 0);
}
