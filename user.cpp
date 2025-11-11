#include "user.h"

User::User(QObject *parent)
    : QObject(parent)
    , m_userId("")
    , m_userName("")
    , m_score(0)
    , m_isOnline(false)
{
}

User::User(const QString &userId, const QString &userName, QObject *parent)
    : QObject(parent)
    , m_userId(userId)
    , m_userName(userName)
    , m_score(0)
    , m_isOnline(true)
{
}

void User::setScore(int score)
{
    if (m_score != score) {
        m_score = score;
        emit scoreChanged(m_score);
    }
}

void User::setOnline(bool online)
{
    if (m_isOnline != online) {
        m_isOnline = online;
        emit onlineStatusChanged(m_isOnline);
    }
}

void User::addScore(int points)
{
    setScore(m_score + points);
}

void User::resetScore()
{
    setScore(0);
}
