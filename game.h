#ifndef GAME_H
#define GAME_H

#include <QObject>
#include <QString>
#include <QVector>

enum class GameState {
    Waiting,
    Running,
    Finished
};

class Game : public QObject {
    Q_OBJECT
public:
    explicit Game(QObject *parent = nullptr);
    virtual ~Game();

    // 基本信息
    QString gameId() const { return m_gameId; }
    void setGameId(const QString &id) { m_gameId = id; }

    const QVector<QString>& playerIds() const { return m_playerIds; }
    bool addPlayer(const QString &userId);
    bool removePlayer(const QString &userId);
    int playerCount() const { return m_playerIds.size(); }

    // 状态与轮次
    GameState state() const { return m_state; }
    int currentPlayerIndex() const { return m_currentPlayerIndex; }
    QString currentPlayerId() const;

    // 生命周期
    virtual bool start() = 0;      // 派生类实现
    virtual void end();            // 可被派生类扩展

    // 游戏类型标识
    virtual QString gameType() const = 0;

signals:
    void gameStarted();
    void gameFinished();
    void turnChanged(int currentIndex, const QString &currentPlayerId);
    void stateChanged(GameState newState);

protected:
    void setState(GameState newState);
    void setPlayers(const QVector<QString> &players);
    void setCurrentPlayerIndex(int index);
    bool advanceTurn(); // 顺序轮转
    void setCurrentPlayerById(const QString &userId);

protected:
    QString m_gameId;
    QVector<QString> m_playerIds;
    GameState m_state;
    int m_currentPlayerIndex;
};

#endif // GAME_H
