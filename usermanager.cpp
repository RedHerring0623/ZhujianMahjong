#include "usermanager.h"
#include "user.h"

#include <QMutexLocker>

UserManager *UserManager::s_instance = nullptr;
QMutex UserManager::s_instanceMutex;

UserManager &UserManager::instance()
{
    QMutexLocker locker(&s_instanceMutex);
    if (s_instance == nullptr) {
        s_instance = new UserManager();
    }
    return *s_instance;
}

void UserManager::releaseInstance()
{
    QMutexLocker locker(&s_instanceMutex);
    if (s_instance != nullptr) {
        delete s_instance;
        s_instance = nullptr;
    }
}

QSharedPointer<User> UserManager::createUser(const QString &userId, const QString &userName)
{
    QSharedPointer<User> createdUser;
    {
        QMutexLocker locker(&m_userMutex);
        if (m_usersById.contains(userId)) {
            return m_usersById.value(userId);
        }

        createdUser = registerUserInternal(userId, userName);
        m_usersById.insert(userId, createdUser);
    }

    emit userCreated(createdUser.data());
    return createdUser;
}

bool UserManager::removeUser(const QString &userId)
{
    QSharedPointer<User> removedUser;
    {
        QMutexLocker locker(&m_userMutex);
        auto iterator = m_usersById.find(userId);
        if (iterator == m_usersById.end()) {
            return false;
        }
        removedUser = iterator.value();
        m_usersById.erase(iterator);
    }

    emit userRemoved(userId);
    return true;
}

QSharedPointer<User> UserManager::getUser(const QString &userId) const
{
    QMutexLocker locker(&m_userMutex);
    if (!m_usersById.contains(userId)) {
        return QSharedPointer<User>();
    }
    return m_usersById.value(userId);
}

QVector<QSharedPointer<User>> UserManager::getAllUsers() const
{
    QMutexLocker locker(&m_userMutex);
    return m_usersById.values().toVector();
}

QVector<QSharedPointer<User>> UserManager::getOnlineUsers() const
{
    QVector<QSharedPointer<User>> onlineUsers;
    {
        QMutexLocker locker(&m_userMutex);
        const auto values = m_usersById.values();
        onlineUsers.reserve(values.size());
        for (const QSharedPointer<User> &user : values) {
            if (user->isOnline()) {
                onlineUsers.append(user);
            }
        }
    }
    return onlineUsers;
}

bool UserManager::setUserOnline(const QString &userId, bool isOnline)
{
    QSharedPointer<User> user = getUser(userId);
    if (user.isNull()) {
        return false;
    }
    user->setOnline(isOnline);
    return true;
}

bool UserManager::updateUserScore(const QString &userId, int newScore)
{
    QSharedPointer<User> user = getUser(userId);
    if (user.isNull()) {
        return false;
    }
    user->setScore(newScore);
    return true;
}

bool UserManager::addUserScore(const QString &userId, int deltaScore)
{
    QSharedPointer<User> user = getUser(userId);
    if (user.isNull()) {
        return false;
    }
    user->addScore(deltaScore);
    return true;
}

UserManager::UserManager(QObject *parent)
    : QObject(parent)
{
}

UserManager::~UserManager()
{
    QMutexLocker locker(&m_userMutex);
    m_usersById.clear();
}

QSharedPointer<User> UserManager::registerUserInternal(const QString &userId, const QString &userName)
{
    return QSharedPointer<User>::create(userId, userName);
}
