//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs.modules.clipboard
import qs.modules.controlcenter
import qs.modules.desktop
import qs.modules.launcher
import qs.modules.lockscreen
import qs.modules.notifications
import qs.modules.osd
import qs.modules.panel
import qs.modules.screenshot
import qs.modules.services
import qs.modules.settings

ShellRoot {
    id: root

    OutputMemory {
    }

    SuspendLock {
    }

    Panel {
    }

    Launcher {
    }

    ClipboardPanel {
    }

    OsdWindow {
    }

    NotificationToastWindow {
    }

    LockScreen {
    }

    SettingsPanel {
    }

    ScreenshotPanel {
    }

    DesktopWidgetLayer {
    }

    PowerMenuModal {
    }

}
