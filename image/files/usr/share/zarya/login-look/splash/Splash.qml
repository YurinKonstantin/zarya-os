/*
    SPDX-FileCopyrightText: 2026 Zarya OS
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: root
    color: "#f6f9ff"
    property int stage

    Image {
        anchors.fill: parent
        source: "file:///usr/share/plymouth/themes/zarya/watermark.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    Image {
        id: busyIndicator
        width: Kirigami.Units.gridUnit * 3
        height: width
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Kirigami.Units.gridUnit * 4
        asynchronous: true
        smooth: true
        source: "file:///usr/share/plymouth/themes/zarya/animation-0001.png"
        sourceSize.width: width
        sourceSize.height: width
        RotationAnimator on rotation {
            from: 0
            to: 360
            duration: 2000
            loops: Animation.Infinite
            running: Kirigami.Units.longDuration > 1
        }
    }
}
