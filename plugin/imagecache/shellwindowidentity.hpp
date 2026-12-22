#pragma once

#include <QObject>

class ShellWindowIdentity final : public QObject {
public:
    explicit ShellWindowIdentity(QObject* parent);

protected:
    bool eventFilter(QObject* watched, QEvent* event) override;
};
