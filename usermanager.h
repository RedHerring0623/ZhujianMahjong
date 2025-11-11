#ifndef USERMANAGER_H
#define USERMANAGER_H

#include <QObject>
#include <QHash>
#include <QMutex>
#include <QSharedPointer>
#include <QVector>

class User;

class UserManager : public QObject
{
    Q_OBJECT
public:
    static UserManager &instance();
    static void releaseInstance();

    QSharedPointer<User> createUser(const QString &userId, const QString &userName);
    bool removeUser(const QString &userId);

    QSharedPointer<User> getUser(const QString &userId) const;
    QVector<QSharedPointer<User>> getAllUsers() const;
    QVector<QSharedPointer<User>> getOnlineUsers() const;

    bool setUserOnline(const QString &userId, bool isOnline);
    bool updateUserScore(const QString &userId, int newScore);
    bool addUserScore(const QString &userId, int deltaScore);

signals:
    void userCreated(User *user);
    void userRemoved(const QString &userId);

private:
    explicit UserManager(QObject *parent = nullptr);
    ~UserManager() override;

    static UserManager *s_instance;
    static QMutex s_instanceMutex;

    QSharedPointer<User> registerUserInternal(const QString &userId, const QString &userName);

    mutable QMutex m_userMutex;
    QHash<QString, QSharedPointer<User>> m_usersById;
};

#endif // USERMANAGER_H
