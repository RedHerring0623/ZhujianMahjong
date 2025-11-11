#ifndef GAMECONTROL_H
#define GAMECONTROL_H

#include <QObject>
#include <QString>
#include <QVector>
#include <QHash>
#include <QSharedPointer>

#include "game.h"
#include "mahjonggame.h"

class GameControl : public QObject {
    Q_OBJECT
public:
    explicit GameControl(const QString &roomId, QObject *parent = nullptr);
    ~GameControl() override;

    QString roomId() const { return m_roomId; }

    // 房间用户管理
    bool join(const QString &userId);    // 返回是否成功加入
    bool leave(const QString &userId);   // 返回是否成功离开
    QVector<QString> players() const { return m_playerIds; }
    bool isFull() const { return m_playerIds.size() >= 4; }

    // 游戏控制
    bool startGame();
    void endGame();

    // 操作代理（针对当前玩家）
    bool drawTile();
    bool discardTile(int handIndex);

    // 访问
    QSharedPointer<MahjongGame> mahjong() const { return m_mahjongGame; }
    QSharedPointer<Game> game() const { return m_game; }

signals:
    void playerJoined(const QString &userId);
    void playerLeft(const QString &userId);
    void gameStarted(const QString &roomId);
    void gameEnded(const QString &roomId);

private:
    bool canStartGame() const;

private:
    QString m_roomId;
    QVector<QString> m_playerIds; // userIds 顺序即座位顺序

    QSharedPointer<Game> m_game; // 抽象指针（便于未来支持多游戏）
    QSharedPointer<MahjongGame> m_mahjongGame; // 当前仅麻将
};

#endif // GAMECONTROL_H
