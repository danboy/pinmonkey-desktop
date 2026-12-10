pragma Singleton
import QtQuick
import Quickshell

// Open-Meteo WMO weathercode -> icon/text mapping, shared by WeatherWidget and
// SnowWidget (both consume the same Open-Meteo `weathercode` field).
Singleton {
    id: root

    function iconName(code) {
        if (code === 0)
            return "weather-clear-symbolic";

        if (code <= 3)
            return "weather-few-clouds-symbolic";

        if (code === 45 || code === 48)
            return "weather-fog-symbolic";

        if (code >= 51 && code <= 57)
            return "weather-showers-scattered-symbolic";

        if ((code >= 61 && code <= 67) || (code >= 80 && code <= 82))
            return "weather-showers-symbolic";

        if ((code >= 71 && code <= 77) || code === 85 || code === 86)
            return "weather-snow-symbolic";

        if (code >= 95)
            return "weather-storm-symbolic";

        return "weather-overcast-symbolic";
    }

    function conditionText(code) {
        if (code === 0)
            return "Clear";

        if (code <= 3)
            return "Partly cloudy";

        if (code === 45 || code === 48)
            return "Fog";

        if (code >= 51 && code <= 57)
            return "Drizzle";

        if ((code >= 61 && code <= 67) || (code >= 80 && code <= 82))
            return "Rain";

        if ((code >= 71 && code <= 77) || code === 85 || code === 86)
            return "Snow";

        if (code >= 95)
            return "Thunderstorm";

        return "Overcast";
    }
}
