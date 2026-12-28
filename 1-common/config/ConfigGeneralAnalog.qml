// General settings shared by the analogue clocks (symlinked into each package
// as ConfigGeneral.qml).

import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils

KCMUtils.SimpleKCM {
    property alias cfg_showSeconds: showSecondsCheck.checked

    Kirigami.FormLayout {
        QQC2.CheckBox {
            id: showSecondsCheck
            Kirigami.FormData.label: i18n("Second hand:")
            text: i18n("Show the second hand")
        }
    }
}
