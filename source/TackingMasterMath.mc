// ============================================================================
// TackingMasterMath.mc  (bata.2 — type-fixed)
// ----------------------------------------------------------------------------
// Purpose : Angle normalization helpers shared across the project.
//           Float-safe; does not use '%'.
// ============================================================================

using Toybox.Math as Math;
using Toybox.Lang as Lang;

// [0,360) float normalization (no '%')
// Returns: Float in [0.0, 360.0)
function normalize360f(deg as Lang.Float) as Lang.Float {
    var a = deg - 360.0 * Math.floor(deg / 360.0);
    if (a < 0.0) { a += 360.0; }
    if (a >= 360.0) { a -= 360.0; }
    return a;
}

// [0,359] integer normalization
// Param  : Float (accept Float everywhere; call sites use .toFloat() as needed)
// Returns: Long in [0, 359]
function normalize360i(deg as Lang.Float) as Lang.Long {
    var r = Math.round(normalize360f(deg)).toLong();
    if (r >= 360) { r -= 360; }
    if (r < 0)    { r += 360; }
    return r;
}

// ----------------------------------------------------------------------------
// [-180, 180) float normalization without '%'.
// Returns Float in [-180.0, 180.0).
function normalize180f(deg as Lang.Float) as Lang.Float {
    var a = normalize360f(deg);
    if (a >= 180.0) { a -= 360.0; }
    return a;
}

// ----------------------------------------------------------------------------
// [-180, 180] integer normalization (rounded).
// Returns Long in [-180, 180].
function normalize180i(deg as Lang.Float) as Lang.Long {
    var r = Math.round(normalize180f(deg)).toLong();
    if (r > 180)  { r -= 360; }
    if (r < -180) { r += 360; }
    return r;
}
