#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <sqlite3.h>
#include <memory>

using namespace godot;

namespace {
// The client only stores 64-bit integers and UTF-8 text. Each call runs one
// prepared statement. An empty result set is successful, null means failure.
class MahjongDatabase : public RefCounted {
    GDCLASS(MahjongDatabase, RefCounted)
    sqlite3 *db = nullptr;
    String error;

    Variant failed() {
        error = db ? String::utf8(sqlite3_errmsg(db)) : String("Database not open");
        return {};
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("open", "path"), &MahjongDatabase::open);
        ClassDB::bind_method(D_METHOD("query", "statement", "bindings"), &MahjongDatabase::query);
        ClassDB::bind_method(D_METHOD("last_error"), &MahjongDatabase::last_error);
    }

public:
    ~MahjongDatabase() override {
        if (db) sqlite3_close_v2(db);
    }

    String last_error() const { return error; }

    bool open(const String &path) {
        if (db) return false;
        if (sqlite3_open_v2(path.utf8().get_data(), &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nullptr) != SQLITE_OK) {
            failed();
            sqlite3_close_v2(db);
            db = nullptr;
            return false;
        }
        sqlite3_busy_timeout(db, 500);
        return true;
    }

    Variant query(const String &statement, const Array &bindings) {
        sqlite3_stmt *raw = nullptr;
        if (!db || sqlite3_prepare_v2(db, statement.utf8().get_data(), -1, &raw, nullptr) != SQLITE_OK)
            return failed();
        std::unique_ptr<sqlite3_stmt, decltype(&sqlite3_finalize)> stmt(raw, sqlite3_finalize);
        if (!raw || sqlite3_bind_parameter_count(raw) != bindings.size()) {
            error = "Invalid statement or parameter count";
            return {};
        }
        for (int i = 0; i < bindings.size(); ++i) {
            const Variant &v = bindings[i];
            int rc;
            if (v.get_type() == Variant::INT) {
                rc = sqlite3_bind_int64(raw, i + 1, int64_t(v));
            } else if (v.get_type() == Variant::STRING) {
                auto text = String(v).utf8();
                rc = sqlite3_bind_text(raw, i + 1, text.get_data(), text.length(), SQLITE_TRANSIENT);
            } else {
                error = "Expected integer or text";
                return {};
            }
            if (rc != SQLITE_OK) return failed();
        }
        Array rows;
        int rc;
        while ((rc = sqlite3_step(raw)) == SQLITE_ROW) {
            Dictionary row;
            for (int i = 0; i < sqlite3_column_count(raw); ++i) {
                auto key = String::utf8(sqlite3_column_name(raw, i));
                switch (sqlite3_column_type(raw, i)) {
                    case SQLITE_INTEGER:
                        row[key] = int64_t(sqlite3_column_int64(raw, i));
                        break;
                    case SQLITE_TEXT:
                        row[key] = String::utf8(reinterpret_cast<const char *>(sqlite3_column_text(raw, i)),
                                                sqlite3_column_bytes(raw, i));
                        break;
                    default:
                        error = "Expected integer or text column";
                        return {};
                }
            }
            rows.append(row);
        }
        if (rc != SQLITE_DONE) return failed();
        error = String();
        return rows;
    }
};
}

void register_mahjong_database() {
    ClassDB::register_class<MahjongDatabase>();
}
