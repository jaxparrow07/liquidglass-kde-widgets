import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils

KCMUtils.SimpleKCM {
    property alias cfg_use24Hour: use24HourCheck.checked

    Kirigami.FormLayout {
        QQC2.CheckBox {
            id: use24HourCheck
            Kirigami.FormData.label: i18n("24-hour clock:")
            text: i18n("Show hours from 00 to 23")
        }
    }
}
