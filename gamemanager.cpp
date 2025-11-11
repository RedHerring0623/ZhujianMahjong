#include "gamemanager.h"

#include <QMutexLocker>

GameManager *GameManager::s_instance = nullptr;
QMutex GameManager::s_instanceMutex;

GameManager &GameManager::instance() {
    QMutexLocker locker(&s_instanceMutex);
    if (s_instance == nullptr) {
        s_instance = new GameManager();
    }
    return *s_instance;
}

void GameManager::releaseInstance() {
    QMutexLocker locker(&s_instanceMutex);
    if (s_instance != nullptr) {
        delete s_instance;
        s_instance = nullptr;
    }
}

GameManager::GameManager(QObject *parent)
    : QObject(parent) {}

GameManager::~GameManager() {
    QMutexLocker locker(&m_roomsMutex);
    m_rooms.clear();
}

QSharedPointer<GameControl> GameManager::createRoom(const QString &roomId) {
    QSharedPointer<GameControl> room;
    {
        QMutexLocker locker(&m_roomsMutex);
        if (m_rooms.contains(roomId)) {
            return m_rooms.value(roomId);
        }
        room.reset(new GameControl(roomId));
        m_rooms.insert(roomId, room);
    }
    emit roomCreated(roomId);
    return room;
}

bool GameManager::destroyRoom(const QString &roomId) {
    {
        QMutexLocker locker(&m_roomsMutex);
        auto it = m_rooms.find(roomId);
        if (it == m_rooms.end()) return false;
        m_rooms.erase(it);
    }
    emit roomDestroyed(roomId);
    return true;
}

QSharedPointer<GameControl> GameManager::getRoom(const QString &roomId) const {
    QMutexLocker locker(&m_roomsMutex);
    return m_rooms.value(roomId);
}

QList<QString> GameManager::roomIds() const {
    QMutexLocker locker(&m_roomsMutex);
    return m_rooms.keys();
}
