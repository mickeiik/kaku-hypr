import QtQuick

// A small graph of the last minute: `values` as a filled area, and optionally
// `values2` as a line on top (disk write, network upload). With max 0 the scale
// follows the highest value shown (rates); percentages pass max: 100.
Canvas {
    id: root

    property var values: []
    property var values2: []
    property real max: 0
    property color color: Theme.accent
    property color color2: Theme.purple

    readonly property real scaleTop: max > 0 ? max
        : Math.max(1, Math.max.apply(null, values.concat(values2)) * 1.15)

    implicitHeight: 40

    onValuesChanged: requestPaint()
    onValues2Changed: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    function trace(ctx, list) {
        const step = width / Math.max(1, list.length - 1);
        for (let i = 0; i < list.length; i++) {
            const x = i * step;
            const y = height - 1 - Math.min(1, list[i] / scaleTop) * (height - 2);
            if (i === 0)
                ctx.moveTo(x, y);
            else
                ctx.lineTo(x, y);
        }
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.fillStyle = Theme.bgAlt;
        ctx.fillRect(0, 0, width, height);
        ctx.lineWidth = 1.5;
        ctx.lineJoin = "round";

        if (values.length > 1) {
            ctx.beginPath();
            trace(ctx, values);
            ctx.lineTo(width, height);
            ctx.lineTo(0, height);
            ctx.closePath();
            ctx.fillStyle = Qt.alpha(color, 0.25);
            ctx.fill();

            ctx.beginPath();
            trace(ctx, values);
            ctx.strokeStyle = color;
            ctx.stroke();
        }
        if (values2.length > 1) {
            ctx.beginPath();
            trace(ctx, values2);
            ctx.strokeStyle = color2;
            ctx.stroke();
        }
    }
}
