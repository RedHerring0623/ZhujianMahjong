#ifndef GAMEMANAGER_H
#define GAMEMANAGER_H

#include <QObject>
#include <QHash>
#include <QMutex>
#include <QSharedPointer>

#include "gamecontrol.h"

class GameManager : public QObject {
    Q_OBJECT
public:
    static GameManager &instance();
    static void releaseInstance();

    // 房间管理
    QSharedPointer<GameControl> createRoom(const QString &roomId);
    bool destroyRoom(const QString &roomId);

    QSharedPointer<GameControl> getRoom(const QString &roomId) const;
    QList<QString> roomIds() const;

signals:
    void roomCreated(const QString &roomId);
    void roomDestroyed(const QString &roomId);

private:
    explicit GameManager(QObject *parent = nullptr);
    ~GameManager() override;

    static GameManager *s_instance;
    static QMutex s_instanceMutex;

    mutable QMutex m_roomsMutex;
    QHash<QString, QSharedPointer<GameControl>> m_rooms;
};

#endif // GAMEMANAGER_H
