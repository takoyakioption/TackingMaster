// ============================================================================
// TackingMasterView.mc  (bata.2 + static-bg for hash marks)
// ----------------------------------------------------------------------------
// Purpose:
//   Render the top screen (wind, boat, COG/SOG, plots). States that affect
//   drawing (WindDirection, DrawBoat/NWSE/Speed/Polar) are reloaded from
//   Application.Storage on every onUpdate() so Action Menu toggles reflect
//   immediately without leaving the app.
// Notes:
//   - BufferedBitmap caches only truly static graphics (outer tick ring).
//   - Angle normalization avoids '%' (float-safe).
//   - WindDirection & laylines are integers (Long). COG is Float.
//   - Low-speed COG stabilization (< 0.3 m/s).
// ============================================================================

using Toybox.WatchUi;
using Toybox.System as System;
using Toybox.Graphics;
using Toybox.Application as Application;
using Toybox.Timer;
using Toybox.Position;
using Toybox.Math;
using Toybox.Lang as Lang;

// Unit/threshold constants
const MS_TO_KNOT = 1.9438444924406;     // m/s -> knots
const COG_STABLE_SOG_THRESHOLD = 0.3;   // m/s  (freeze COG under this speed)

class TackingMasterView extends WatchUi.View {

    // -----------------------------
    // Member variables
    // -----------------------------
    var m_timer as Timer.Timer;

    var m_screenShape;
    var m_width;
    var m_height;

    // Wind parameters
    var m_TackAngle = 90;          // total tack angle in degrees
    var m_WindDirection;           // Long 0..359
    var m_WindDirStarboard;        // Long 0..359
    var m_WindDirPort;             // Long 0..359

    // Position/Speed
    var m_posnInfo = null;
    var m_COG_deg = 0.0;           // float 0..360
    var m_lastStableCOG = 0.0;
    var m_Speed_kn = 0.0;          // float knotsS

    // UI toggles (Storage)
    var m_bDrawBoat;
    var m_bDrawNWSE;
    var m_bDrawSpeedPlot;
    var m_bDrawOrthogonalCogPlot;  // currently fixed false
    var m_bDrawPolarCogPlot;
    var m_bDrawTWA;                 // show/hide TWA text
    var m_bDrawVMG;                 // show/hide VMG text

    // Drawing parameters / state
    var m_CogDotSize = 8;
    var m_boatScale = 1.2;

    // Dynamics (history buffers)
    var m_SpeedHistory = new TackingMasterDynamics(100, false);
    var m_CogHistory   = new TackingMasterDynamics(100, true);

    // Previous line origin (for helper drawing funcs)
    var prevX = 0;
    var prevY = 0;

    // Static background (outer ticks) cached as BufferedBitmap reference
    var m_bgRing   as Graphics.BufferedBitmapReference or Null;
    var m_bgW      as Lang.Number = -1;
    var m_bgH      as Lang.Number = -1;

    // -----------------------------------------------------------------------
    // initialize
    // -----------------------------------------------------------------------
    // Purpose : One-time setup when this View is created.
    // Effects : Creates timer, caches device shape, ensures initial Storage keys.
    function initialize() {
        View.initialize();

        m_timer = new Timer.Timer();
        m_screenShape = System.getDeviceSettings().screenShape;

        // Ensure WindDirection has a sensible initial value in Storage.
        var wd = Application.Storage.getValue("WindDirection");
        if (wd == null) {
            wd = 100; // app default
            Application.Storage.setValue("WindDirection", wd);
        }

        // Safe initial defaults; real values are synced in onUpdate().
        m_bDrawBoat              = true;
        m_bDrawNWSE              = true;
        m_bDrawSpeedPlot         = true;
        m_bDrawPolarCogPlot      = true;
        m_bDrawOrthogonalCogPlot = true;
        m_bDrawTWA               = true;
        m_bDrawVMG               = true;
    }

    // -----------------------------------------------------------------------
    // onLayout
    // -----------------------------------------------------------------------
    // Purpose : Load and set the view layout when required by the framework.
    function onLayout(dc) {
        setLayout(Rez.Layouts.MainLayout(dc));
    }

    // -----------------------------------------------------------------------
    // onTimer
    // -----------------------------------------------------------------------
    // Purpose : Periodic callback (1 Hz) to keep the screen updated.
    // Effects : Triggers a redraw.
    function onTimer() as Void {
        WatchUi.requestUpdate();
    }

    // -----------------------------------------------------------------------
    // onShow
    // -----------------------------------------------------------------------
    // Purpose : Called when the View becomes visible.
    // Effects : Starts the refresh timer and triggers an initial update.
    function onShow() {
        m_timer.stop();
        m_timer.start(method(:onTimer), 1000, true); // 1 Hz refresh
        WatchUi.requestUpdate();
    }

    // -----------------------------------------------------------------------
    // setPosition
    // -----------------------------------------------------------------------
    // Purpose : Receive latest Position.Info from the controller.
    // Effects : Stores info and requests a redraw.
    function setPosition(info) {
        m_posnInfo = info;
        WatchUi.requestUpdate();
    }

    // -----------------------------------------------------------------------
    // rebuildStaticBgIfNeeded
    // -----------------------------------------------------------------------
    // Purpose : Ensure the static BufferedBitmap (outer tick ring) exists and
    //           matches current width/height. Falls back to dynamic drawing
    //           when unsupported/unavailable.
    // Effects : May (re)allocate a buffered bitmap reference, or clear it.
    function rebuildStaticBgIfNeeded() {
        // Guard: invalid geometry → do nothing
        if (m_width == null || m_height == null || m_width <= 0 || m_height <= 0) {
            m_bgRing = null; m_bgW = -1; m_bgH = -1;
            return;
        }

        // Already built for this size → reuse
        if (m_bgRing != null && m_bgW == m_width && m_bgH == m_height) {
            return;
        }

        // Runtime feature detection: old runtimes may not provide this API
        if (!(Graphics has :createBufferedBitmap)) {
            m_bgRing = null; m_bgW = -1; m_bgH = -1;
            return;
        }

        // Try to build the buffered background; on failure, fall back
        try {
            // Create a buffered bitmap REFERENCE (memory-friendly). Keep the
            // palette minimal (black/blue) to reduce footprint.
            var bbRef = Graphics.createBufferedBitmap({
                :width  => m_width,
                :height => m_height,
                :palette => [ Graphics.COLOR_BLACK, Graphics.COLOR_BLUE ]
            });

            // Obtain the underlying instance and a drawing context for it
            var bb  = bbRef.get();
            var bdc = bb.getDc();

            // Clear and draw only truly static elements (outer tick ring)
            bdc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            bdc.clear();
            drawHashMarks(bdc);

            // Cache the reference; drawing can blit the reference directly
            m_bgRing = bbRef;
            m_bgW = m_width; m_bgH = m_height;

        } catch(e) {
            // Low memory or device-specific differences → safe fallback
            m_bgRing = null; m_bgW = -1; m_bgH = -1;
        }
    }

    // -----------------------------------------------------------------------
    // syncStateFromStorage
    // -----------------------------------------------------------------------
    // Purpose : Sync UI-affecting state from Storage to local fields.
    // Effects : Writes defaults back to Storage when keys are missing.
    function syncStateFromStorage() {
        // WindDirection (default 100 deg, persist default if missing)
        var wd = Application.Storage.getValue("WindDirection");
        if (wd == null) {
            wd = 100;
            Application.Storage.setValue("WindDirection", wd);
        }

        // Force integer (Long) for wind direction and laylines
        m_WindDirection = normalize360i(wd.toFloat());

        var tackHalf = Math.round(m_TackAngle / 2).toLong();
        m_WindDirStarboard = normalize360i((m_WindDirection + tackHalf).toFloat());
        m_WindDirPort      = normalize360i((m_WindDirection - tackHalf).toFloat());

        // Visibility toggles: read-with-default then persist (no Nulls)
        var v;

        v = Application.Storage.getValue("DrawBoat");
        if (v == null) { v = true;  Application.Storage.setValue("DrawBoat", v); }
        m_bDrawBoat = (v != false);

        v = Application.Storage.getValue("DrawNWSE");
        if (v == null) { v = false; Application.Storage.setValue("DrawNWSE", v); }
        m_bDrawNWSE = (v != false);

        v = Application.Storage.getValue("DrawSpeedPlot");
        if (v == null) { v = true;  Application.Storage.setValue("DrawSpeedPlot", v); }
        m_bDrawSpeedPlot = (v != false);

        v = Application.Storage.getValue("DrawPolarCogPlot");
        if (v == null) { v = false; Application.Storage.setValue("DrawPolarCogPlot", v); }
        m_bDrawPolarCogPlot = (v != false);

        // Orthogonal plot is currently fixed off
        m_bDrawOrthogonalCogPlot = false;

        v = Application.Storage.getValue("DrawTWA");
        if (v == null) { v = true; Application.Storage.setValue("DrawTWA", v); }
        m_bDrawTWA = (v != false);

        v = Application.Storage.getValue("DrawVMG");
        if (v == null) { v = true; Application.Storage.setValue("DrawVMG", v); }
        m_bDrawVMG = (v != false);
    }

    // -----------------------------------------------------------------------
    // onUpdate
    // -----------------------------------------------------------------------
    // Purpose : Main drawing routine for the view.
    // Steps   :
    //   1) Base layout
    //   2) Sync state from Storage
    //   3) Compute COG/SOG with guards (low-speed stabilization)
    //   4) Update histories when valid
    //   5) Draw static layer (buffered) + dynamic layers
    function onUpdate(dc) {
        m_width  = dc.getWidth();
        m_height = dc.getHeight();

        // Base layout
        View.onUpdate(dc);

        // Sync state from Storage
        syncStateFromStorage();

        // Compute COG/SOG with guards
        var headingRad = (m_posnInfo != null) ? m_posnInfo.heading : null;
        var speedMs    = (m_posnInfo != null) ? m_posnInfo.speed   : null;
        var hasHeading = (headingRad != null);
        var hasSpeed   = (speedMs != null);

        m_Speed_kn = hasSpeed ? (speedMs * MS_TO_KNOT) : 0.0;

        if (hasHeading && hasSpeed && speedMs >= COG_STABLE_SOG_THRESHOLD) {
            m_COG_deg = normalize360f(headingRad / Math.PI * 180.0);
            m_lastStableCOG = m_COG_deg;
        } else {
            m_COG_deg = m_lastStableCOG;
        }

        // Update histories (avoid junk/invalid values)
        if (m_Speed_kn >= 0.0 && m_Speed_kn < 99.9) {
            m_SpeedHistory.push(m_Speed_kn);
        }
        if (hasSpeed && speedMs >= COG_STABLE_SOG_THRESHOLD) {
            m_CogHistory.push(m_COG_deg);
        }

        // --- Drawing sequence ---------------------------------------------

        // 1) Static outer ticks (BufferedBitmap) or fallback
        rebuildStaticBgIfNeeded();
        if (m_bgRing != null) {
            dc.drawBitmap(0, 0, m_bgRing);
        } else {
            // Fallback: draw dynamically when no static cache is available
            drawHashMarks(dc);
        }

        // 2) Cardinal letters (N/E/S/W) relative to wind if enabled
        drawNorth(dc);

        // 3) Boat silhouette if enabled
        drawBoat(dc);

        // 4) Laylines centered on wind direction
        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_BLACK);
        dc.setPenWidth(2);
        moveToOrigoC(dc, -m_width * Math.sin(Math.PI / 4), -m_height * Math.sin(Math.PI / 4));
        lineToOrigoC(dc, 0, 0);
        lineToOrigoC(dc,  m_width * Math.sin(Math.PI / 4), -m_height * Math.sin(Math.PI / 4));
        dc.drawArc(m_width/2, m_height/2, m_height/2 - 20,
                   Graphics.ARC_CLOCKWISE,
                   180 - m_TackAngle/2, m_TackAngle/2);

        // 5) Wind direction labels (integers)
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(m_width/2,     m_height/2 - 115, Graphics.FONT_TINY,  m_WindDirection,    Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(m_width/5,     m_height/2 - 70,  Graphics.FONT_TINY,  m_WindDirPort,      Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(m_width/5 * 4, m_height/2 - 70,  Graphics.FONT_TINY,  m_WindDirStarboard, Graphics.TEXT_JUSTIFY_RIGHT);

        // 6) COG plot(s)
        drawCogPlot(dc);

        // 7) COG dot on circumference
        drawCogDot(dc);

        // 8) Speed plot / text
        drawSpeedPlot(dc);

        // 9) TWA / VMG text overlays
        drawTwaVmg(dc);

        // 10) COG value inside a circle
        var fontHeight = dc.getFontHeight(Graphics.FONT_TINY);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillCircle(m_width/2, m_height/2, 25);
        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_BLUE);
        dc.drawCircle(m_width/2, m_height/2, 25);
        dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_BLACK);
        dc.drawText(m_width/2, m_height/2 - fontHeight/2, Graphics.FONT_TINY, m_COG_deg.toNumber(), Graphics.TEXT_JUSTIFY_CENTER);

        // 11) Time text
        var myTime = System.getClockTime();
        var myTimeText = myTime.hour.format("%02d") + ":" + myTime.min.format("%02d") + ":" + myTime.sec.format("%02d");
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(m_width/2, m_height/2 + 70, Graphics.FONT_XTINY, myTimeText, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // -----------------------------------------------------------------------
    // onHide
    // -----------------------------------------------------------------------
    // Purpose : Stop timers and release bitmap references when the view hides.
    // Effects : Clears buffered background so it will be rebuilt on next show.
    function onHide() {
        m_timer.stop();
        m_bgRing = null; m_bgW = -1; m_bgH = -1;
    }

    // -----------------------------------------------------------------------
    // drawHashMarks (static-safe: used by buffered bg builder)
    // -----------------------------------------------------------------------
    // Purpose : Draw the outer tick ring (independent of wind).
    // Notes   : Safe to cache; does not include wind-relative elements.
    function drawHashMarks(dc) {
        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);

        if (System.SCREEN_SHAPE_ROUND == m_screenShape) {
            var sX, sY;
            var eX, eY;
            var outerRad = m_width / 2;
            var innerRad = outerRad - 9;

            // Thick tick marks every 10 degrees
            for (var i = 0; i < 2 * Math.PI ; i += (Math.PI / 18)) {
                sY = outerRad + innerRad * Math.sin(i);
                eY = outerRad + outerRad * Math.sin(i);
                sX = outerRad + innerRad * Math.cos(i);
                eX = outerRad + outerRad * Math.cos(i);
                dc.drawLine(sX, sY, eX, eY);
            }

            // Fine tick marks (every ~2 degrees)
            innerRad = outerRad - 5;
            for (var j = 0; j < 2 * Math.PI ; j += (Math.PI / 90)) {
                sY = outerRad + innerRad * Math.sin(j);
                eY = outerRad + outerRad * Math.sin(j);
                sX = outerRad + innerRad * Math.cos(j);
                eX = outerRad + outerRad * Math.cos(j);
                dc.drawLine(sX, sY, eX, eY);
            }
        } else {
            // Rectangular: top/bottom ticks at quarter points
            var coords = [0, m_width / 4, (3 * m_width) / 4, m_width];
            for (var k = 0; k < coords.size(); k += 1) {
                var dx = ((m_width / 2.0) - coords[k]) / (m_height / 2.0);
                var upperX = coords[k] + (dx * 10);
                // Upper hash marks
                dc.fillPolygon([[coords[k] - 1, 2], [upperX - 1, 12], [upperX + 1, 12], [coords[k] + 1, 2]]);
                // Lower hash marks
                dc.fillPolygon([[coords[k] - 1, m_height - 2], [upperX - 1, m_height - 12], [upperX + 1, m_height - 12], [coords[k] + 1, m_height - 2]]);
            }
        }
    }

    // -----------------------------------------------------------------------
    // drawNorth (dynamic: depends on wind)
    // -----------------------------------------------------------------------
    // Purpose : Draw cardinal letters (N/E/S/W) relative to current wind.
    function drawNorth(dc) {
        if (!m_bDrawNWSE) { return; }

        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_BLACK);
        var fontHeight = dc.getFontHeight(Graphics.FONT_TINY);

        var i = -(m_WindDirection + 90) / 180.0 * Math.PI;
        var X = ((m_width / 2) - 20) * Math.cos(i);
        var Y = ((m_height / 2) - 20) * Math.sin(i);
        dc.drawText(X + (m_width / 2), Y + (m_height / 2) - fontHeight/2, Graphics.FONT_TINY, "N", Graphics.TEXT_JUSTIFY_CENTER);

        i = -(m_WindDirection) / 180.0 * Math.PI;
        X = ((m_width / 2) - 20) * Math.cos(i);
        Y = ((m_height / 2) - 20) * Math.sin(i);
        dc.drawText(X + (m_width / 2), Y + (m_height / 2) - fontHeight/2, Graphics.FONT_TINY, "E", Graphics.TEXT_JUSTIFY_CENTER);

        i = -(m_WindDirection - 90) / 180.0 * Math.PI;
        X = ((m_width / 2) - 20) * Math.cos(i);
        Y = ((m_height / 2) - 20) * Math.sin(i);
        dc.drawText(X + (m_width / 2), Y + (m_height / 2) - fontHeight/2, Graphics.FONT_TINY, "S", Graphics.TEXT_JUSTIFY_CENTER);

        i = -(m_WindDirection + 180) / 180.0 * Math.PI;
        X = ((m_width / 2) - 20) * Math.cos(i);
        Y = ((m_height / 2) - 20) * Math.sin(i);
        dc.drawText(X + (m_width / 2), Y + (m_height / 2) - fontHeight/2, Graphics.FONT_TINY, "W", Graphics.TEXT_JUSTIFY_CENTER);
    }

    // -----------------------------------------------------------------------
    // drawCogDot (dynamic)
    // -----------------------------------------------------------------------
    // Purpose : Draw the current COG as a dot on the circumference.
    function drawCogDot(dc) {
        var i = -(m_WindDirection + 90 - m_COG_deg) / 180.0 * Math.PI;
        var X = ((m_width / 2) - m_CogDotSize) * Math.cos(i);
        var Y = ((m_height / 2) - m_CogDotSize) * Math.sin(i);

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(X + (m_width / 2), Y + (m_height / 2), m_CogDotSize + 2);
        dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(X + (m_width / 2), Y + (m_height / 2), m_CogDotSize);
    }

    // -----------------------------------------------------------------------
    // drawBoat (dynamic)
    // -----------------------------------------------------------------------
    // Purpose : Draw a boat silhouette rotated to wind-relative COG.
    function drawBoat(dc) {
        if (!m_bDrawBoat) { return; }

        var WD = -(m_WindDirection + 90 - m_COG_deg) / 180.0 * Math.PI;
        WD = WD + Math.PI / 2;

        var arrayBoat = [
            [+  0, - 50], [+  6, - 40], [+ 10, - 30], [+ 13, - 20], [+ 15, - 10],
            [+ 16, -  0], [+ 17, + 20], [+ 17, + 30], [+ 16, + 40], [+ 13, + 50],
            [- 13, + 50], [- 16, + 40], [- 17, + 30], [- 17, + 20], [- 16, -  0],
            [- 15, - 10], [- 13, - 20], [- 10, - 30], [-  6, - 40], [-  0, - 50]
        ];

        m_boatScale = 1.2;
        for (var i = 0; i < arrayBoat.size(); i += 1) {
            arrayBoat[i][0] = arrayBoat[i][0] * m_boatScale;
            arrayBoat[i][1] = arrayBoat[i][1] * m_boatScale;
        }

        var X = arrayBoat[0][0];
        var Y = arrayBoat[0][1];
        var COS = Math.cos(WD);
        var SIN = Math.sin(WD);

        dc.setPenWidth(5);
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);

        moveToOrigoC(dc, (X * COS) - (Y * SIN), (X * SIN) + (Y * COS));
        for (var j = 1; j < arrayBoat.size(); j += 1) {
            X = arrayBoat[j][0];
            Y = arrayBoat[j][1];
            lineToOrigoC(dc, (X * COS) - (Y * SIN), (X * SIN) + (Y * COS));
        }
    }

    // -----------------------------------------------------------------------
    // drawSpeedPlot
    // -----------------------------------------------------------------------
    // Purpose : Draw the speed history (strip chart) or just the SOG text.
    function drawSpeedPlot(dc) {
        var plotWidth  = (m_width / 2) + 5;
        var plotHeight = 35;

        if (m_bDrawSpeedPlot) {
            m_SpeedHistory.drawPlot(10, m_height/2 + 33, plotWidth, plotHeight, dc);

            dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
            dc.drawText(m_width * 0.75, m_height/2 + 33, Graphics.FONT_SMALL,
                        m_Speed_kn.format("%.1f") + " kn", Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
            dc.drawText(m_width/2, m_height/2 + 33, Graphics.FONT_SMALL,
                        m_Speed_kn.format("%.1f") + " kn", Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // -----------------------------------------------------------------------
    // drawCogPlot
    // -----------------------------------------------------------------------
    // Purpose : Draw the COG histories: optional orthogonal plot and/or polar plot.
    function drawCogPlot(dc) {
        var plotWidth  = m_width / 2;
        var plotHeight = 35;

        if (m_bDrawOrthogonalCogPlot) {
            dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            m_CogHistory.drawPlot(10, m_height/2 + 33, plotWidth, plotHeight, dc);
        }

        if (m_bDrawPolarCogPlot) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(4);
            m_CogHistory.drawPolarPlot(dc, m_width, m_height, m_WindDirection);

            dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            m_CogHistory.drawPolarPlot(dc, m_width, m_height, m_WindDirection);
        }
    }

    // -----------------------------------------------------------------------
    // drawTwaVmg (dynamic)
    // -----------------------------------------------------------------------
    // Purpose : Draw textual TWA (deg) and VMG (kn) overlays when enabled.
    // Notes   : TWA uses signed convention [-180, 180]: starboard positive,
    //           port negative. VMG is signed: upwind positive, downwind negative.
    function drawTwaVmg(dc) {
        if (!m_bDrawTWA && !m_bDrawVMG) { return; }

        // Compute signed TWA relative to wind (deg)
        var twaF = normalize180f(m_WindDirection.toFloat() - m_COG_deg);
        var twaI = Math.round(twaF).toLong();

        // Compute VMG (kn): SOG * cos(TWA)
        var twaRad = twaF / 180.0 * Math.PI;
        var vmg = m_Speed_kn * Math.cos(twaRad);

        // Compose strings (explicit '+' for positive)
        var twaText = "TWA " + ((twaI > 0) ? ("+" + twaI) : ("" + twaI)) + "°";
        var vmgText = "VMG " + ((vmg >= 0.0) ? ("+" + vmg.format("%.1f")) : vmg.format("%.1f")) + " kn";

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        if (m_bDrawTWA) {
            dc.drawText(m_width * 0.25, m_height/2, Graphics.FONT_XTINY, twaText, Graphics.TEXT_JUSTIFY_CENTER);
        }
        if (m_bDrawVMG) {
            dc.drawText(m_width * 0.77, m_height/2, Graphics.FONT_XTINY, vmgText, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }


    // -----------------------------------------------------------------------
    // moveToOrigoC / lineToOrigoC
    // -----------------------------------------------------------------------
    // Purpose : Helpers for drawing with screen-center origin coordinates.
    function moveToOrigoC(dc, x, y) { prevX = x; prevY = y; }

    function lineToOrigoC(dc, nextX, nextY) {
        dc.drawLine((m_width/2) + prevX, (m_height/2) + prevY,
                    (m_width/2) + nextX, (m_height/2) + nextY);
        prevX = nextX;
        prevY = nextY;
    }
}
