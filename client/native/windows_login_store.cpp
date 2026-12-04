#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <windows.h>
#include <wincred.h>

using namespace godot;

namespace {
class MahjongLoginStore : public RefCounted {
    GDCLASS(MahjongLoginStore, RefCounted)

    static CharWideString target(const String &server) {
        return (String("ZhujianMahjong/login/") + server.sha256_text()).wide_string();
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_static_method("MahjongLoginStore", D_METHOD("read_login", "server"), &MahjongLoginStore::read_login);
        ClassDB::bind_static_method("MahjongLoginStore", D_METHOD("save_login", "server", "username", "password"), &MahjongLoginStore::save_login);
        ClassDB::bind_static_method("MahjongLoginStore", D_METHOD("forget_login", "server"), &MahjongLoginStore::forget_login);
    }

public:
    static Dictionary read_login(const String &server) {
        PCREDENTIALW entry = nullptr;
        Dictionary login;
        if (CredReadW(target(server).get_data(), CRED_TYPE_GENERIC, 0, &entry)) {
            if (entry->UserName && entry->CredentialBlobSize > 0) {
                login["name"] = String(entry->UserName);
                login["password"] = String::utf8(reinterpret_cast<const char *>(entry->CredentialBlob), entry->CredentialBlobSize);
                SecureZeroMemory(entry->CredentialBlob, entry->CredentialBlobSize);
            }
            CredFree(entry);
        }
        return login;
    }

    static bool save_login(const String &server, const String &username, const String &password) {
        auto key = target(server);
        auto user = username.wide_string();
        auto secret = password.utf8();
        if (username.is_empty() || secret.length() == 0 || secret.length() > CRED_MAX_CREDENTIAL_BLOB_SIZE) return false;
        CREDENTIALW entry{};
        entry.Type = CRED_TYPE_GENERIC;
        entry.TargetName = key.ptrw();
        entry.UserName = user.ptrw();
        entry.Persist = CRED_PERSIST_LOCAL_MACHINE;
        entry.CredentialBlob = reinterpret_cast<LPBYTE>(secret.ptrw());
        entry.CredentialBlobSize = static_cast<DWORD>(secret.length());
        const bool saved = CredWriteW(&entry, 0) != FALSE;
        SecureZeroMemory(entry.CredentialBlob, entry.CredentialBlobSize);
        return saved;
    }

    static bool forget_login(const String &server) {
        return CredDeleteW(target(server).get_data(), CRED_TYPE_GENERIC, 0) || GetLastError() == ERROR_NOT_FOUND;
    }
};
}

void register_mahjong_login_store() {
    ClassDB::register_abstract_class<MahjongLoginStore>();
}
