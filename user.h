#ifndef USER_H
#define USER_H

#include <QString>
#include <QObject>

class User : public QObject
{
    Q_OBJECT
public:
    explicit User(QObject *parent = nullptr);
    User(const QString &userId, const QString &userName, QObject *parent = nullptr);
    
    // Getter methods
    QString getUserId() const { return m_userId; }
    QString getUserName() const { return m_userName; }
    int getScore() const { return m_score; }
    bool isOnline() const { return m_isOnline; }
    
    // Setter methods
    void setUserId(const QString &userId) { m_userId = userId; }
    void setUserName(const QString &userName) { m_userName = userName; }
    void setScore(int score);
    void setOnline(bool online);
    
    // Score operations
    void addScore(int points);
    void resetScore();

signals:
    void scoreChanged(int newScore);
    void onlineStatusChanged(bool isOnline);

private:
    QString m_userId;
    QString m_userName;
    int m_score;
    bool m_isOnline;
};

#endif // USER_H
