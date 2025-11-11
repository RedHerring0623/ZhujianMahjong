#ifndef MAINWINDOW_H
#define MAINWINDOW_H

#include <QMainWindow>

class MahjongWidget;

class MainWindow : public QMainWindow
{
    Q_OBJECT
public:
    explicit MainWindow(QWidget *parent = nullptr);
    ~MainWindow() override;

private:
    MahjongWidget *m_widget;
};

#endif // MAINWINDOW_H
