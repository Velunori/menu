// Test-only native wheel injection, including Wayland-style touchpad devices.
#include <QCoreApplication>
#include <QPointingDevice>
#include <QQuickItem>
#include <QQuickWindow>
#include <QWheelEvent>
#include <QQmlExtensionPlugin>
#include <qqml.h>

class WheelInput : public QObject {
    Q_OBJECT
public:
    explicit WheelInput(QObject *parent = nullptr) : QObject(parent),
        mouse("test mouse", 8001, QInputDevice::DeviceType::Mouse, QPointingDevice::PointerType::Generic,
              QInputDevice::Capability::Position | QInputDevice::Capability::Scroll, 1, 3),
        touchpad("test touchpad", 8002, QInputDevice::DeviceType::TouchPad, QPointingDevice::PointerType::Finger,
                 QInputDevice::Capability::Position | QInputDevice::Capability::Scroll | QInputDevice::Capability::PixelScroll, 2, 0) {}
    Q_INVOKABLE bool send(QObject *target, int pixels, int angle, bool smooth) {
        auto *item = qobject_cast<QQuickItem *>(target);
        if (!item || !item->window()) return false;
        const QPointF point = item->mapToScene(QPointF(item->width() / 2, 50));
        QWheelEvent event(point, item->window()->mapToGlobal(point), QPoint(0, pixels), QPoint(0, angle),
                          Qt::NoButton, Qt::NoModifier, smooth ? Qt::ScrollUpdate : Qt::NoScrollPhase,
                          false, Qt::MouseEventNotSynthesized, smooth ? &touchpad : &mouse);
        QCoreApplication::sendEvent(item->window(), &event);
        return true;
    }
private:
    QPointingDevice mouse;
    QPointingDevice touchpad;
};

class WheelProbePlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override { qmlRegisterType<WheelInput>(uri, 1, 0, "WheelInput"); }
};
#include "wheel-input.moc"
