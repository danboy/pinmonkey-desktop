pragma Singleton
import Quickshell

// Buckets for Quickshell.Networking's WifiNetwork.signalStrength, which is 0.0-1.0 (not a
// percentage).
Singleton {
    function iconName(strength) {
        if (strength >= 0.8)
            return "network-wireless-signal-excellent-symbolic";
        if (strength >= 0.55)
            return "network-wireless-signal-good-symbolic";
        if (strength >= 0.3)
            return "network-wireless-signal-ok-symbolic";
        if (strength > 0)
            return "network-wireless-signal-weak-symbolic";
        return "network-wireless-signal-none-symbolic";
    }

    function label(strength) {
        if (strength >= 0.8)
            return "Excellent";
        if (strength >= 0.55)
            return "Good";
        if (strength >= 0.3)
            return "Fair";
        if (strength > 0)
            return "Weak";
        return "None";
    }
}
