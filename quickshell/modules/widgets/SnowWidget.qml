import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs
import qs.modules.components
import qs.modules.services

// Slideshow of Utah ski resort snow conditions/forecast, one resort per slide - same
// carousel pattern as NewsWidget.qml (auto-refreshing data + a separate auto-advance
// Timer cycling `index`), but WidgetLayout-rooted like WeatherWidget.qml since it
// doesn't need full-bleed imagery.
//
// There's no free, stable API for real resort conditions (base depth, lifts/trails
// open) - this uses Open-Meteo (same provider WeatherWidget uses) for forecasted
// snowfall/temperature/conditions per resort instead, batched into one request via
// Open-Meteo's comma-separated lat/lon list support. Base depth and reported 24h
// snowfall come from a separate HTML scrape of skiutah.com/snowreport (see
// refreshSkiUtah below) since that site has no JSON API either.
WidgetLayout {
    id: root

    readonly property var resorts: [
        {
            name: "Alta",
            lat: 40.5897,
            lon: -111.6373
        },
        {
            name: "Snowbird",
            lat: 40.5820,
            lon: -111.6550
        },
        {
            name: "Brighton",
            lat: 40.5977,
            lon: -111.5836
        },
        {
            name: "Solitude",
            lat: 40.6199,
            lon: -111.5924
        },
        {
            name: "Park City",
            lat: 40.6514,
            lon: -111.5080
        },
        {
            name: "Deer Valley",
            lat: 40.6374,
            lon: -111.4783
        },
        {
            name: "Snowbasin",
            lat: 41.2160,
            lon: -111.8569
        },
        {
            name: "Powder Mountain",
            lat: 41.3800,
            lon: -111.7830
        },
        {
            name: "Sundance",
            lat: 40.3919,
            lon: -111.5847
        }
    ]

    property var resortData: []
    property var skiUtahData: ({})
    property int index: 0
    readonly property var slide: root.resortData.length > 0 ? root.resortData[root.index] : null

    function refreshSnow() {
        const lats = root.resorts.map(r => r.lat).join(",");
        const lons = root.resorts.map(r => r.lon).join(",");
        const url = `https://api.open-meteo.com/v1/forecast?latitude=${lats}&longitude=${lons}` + `&temperature_unit=fahrenheit&precipitation_unit=inch&current_weather=true` + `&daily=weathercode,temperature_2m_max,temperature_2m_min,snowfall_sum` + `&timezone=auto&past_days=3&forecast_days=${Config.snowForecastDays + 1}`;

        Http.getJson(url, data => {
            if (!Array.isArray(data))
                return;

            root.resortData = data.map((entry, i) => {
                // past_days=3 puts 3/2/1 days ago at daily.time[0..2] and today at [3] -
                // skip all four for the forecast list (the past 3 are folded into
                // newSnow3Day below, today's live reading is the `current` block).
                const forecast = entry.daily ? entry.daily.time.slice(4).map((date, j) => ({
                        day: Qt.formatDate(new Date(date), "ddd"),
                        weatherCode: entry.daily.weathercode[j + 4],
                        high: Math.round(entry.daily.temperature_2m_max[j + 4]),
                        low: Math.round(entry.daily.temperature_2m_min[j + 4]),
                        snowfall: entry.daily.snowfall_sum[j + 4]
                    })) : [];

                const name = root.resorts[i].name;
                const reported = root.skiUtahData[name];
                const past3 = entry.daily ? entry.daily.snowfall_sum.slice(0, 3) : [0, 0, 0];

                return {
                    name,
                    temperature: entry.current_weather ? entry.current_weather.temperature : null,
                    weatherCode: entry.current_weather ? entry.current_weather.weathercode : -1,
                    newSnow24h: entry.daily ? entry.daily.snowfall_sum[2] : 0,
                    newSnow3Day: past3.reduce((a, b) => a + b, 0),
                    baseDepth: reported ? reported.base : null,
                    reportedSnow24h: reported ? reported.snow24h : null,
                    forecast
                };
            });
        }, "snow");
    }

    // SkiUtah has no stable JSON API for real resort conditions, so this scrapes the
    // "24-hour Snow and Base Totals" list out of the snow report page's HTML (regex,
    // not a DOM parser - Quickshell/QML has no HTML parsing API). Fragile to a SkiUtah
    // redesign; closed/not-yet-open resorts show an "Opening ..." override instead of
    // the two value divs, so they're simply absent from skiUtahData (fields left null).
    // The page has no 3-day/48hr figure at all, only 24-hour - that's the finest-grained
    // real snowfall total available here, so it's what's shown alongside base depth.
    function refreshSkiUtah() {
        Http.getText("https://www.skiutah.com/snowreport", html => {
            const itemRe = /<li class="row">([\s\S]*?)<\/li>/g;
            const nameRe = /<a[^>]*>\s*([^<]+?)\s*<\/a>/;
            const valueRe = /class="col-2[^"]*\bvalue\b[^"]*">([^<]*)<\/div>/g;
            const byName = {};
            let item;

            while ((item = itemRe.exec(html)) !== null) {
                const block = item[1];
                const nameMatch = nameRe.exec(block);
                if (!nameMatch)
                    continue;

                const name = nameMatch[1].trim();
                if (name in byName)
                    continue; // page repeats this list for desktop + mobile nav

                const values = [];
                let value;
                valueRe.lastIndex = 0;
                while ((value = valueRe.exec(block)) !== null)
                    values.push(parseFloat(value[1]));

                if (values.length >= 2 && !isNaN(values[0]) && !isNaN(values[1]))
                    byName[name] = {
                        snow24h: values[0],
                        base: values[1]
                    };
            }

            root.skiUtahData = byName;
            root.refreshSnow(); // re-merge already-fetched forecast data with scraped totals
        }, "skiutah");
    }

    Component.onCompleted: {
        root.refreshSnow();
        root.refreshSkiUtah();
    }

    Timer {
        interval: Config.weatherRefreshIntervalMs
        running: true
        repeat: true
        onTriggered: {
            root.refreshSnow();
            root.refreshSkiUtah();
        }
    }

    Timer {
        interval: 20000
        running: root.resortData.length > 1
        repeat: true
        onTriggered: root.index = (root.index + 1) % root.resortData.length
    }

    RowLayout {
        Layout.fillWidth: true

        Text {
            Layout.fillWidth: true
            text: root.slide ? root.slide.name : "Loading…"
            font.family: Config.fontFamily
            font.bold: true
            font.pixelSize: root.titleFontSize
            color: Config.colText
        }

        Text {
            visible: root.resortData.length > 0
            text: (root.index + 1) + "/" + root.resortData.length
            font.family: Config.fontFamily
            font.pixelSize: root.captionFontSize
            color: Config.colSubtext
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Config.spacingLarge

        IconImage {
            source: Quickshell.iconPath(WeatherCodes.iconName(root.slide ? root.slide.weatherCode : -1), "weather-clear-symbolic")
            implicitSize: Config.weatherIconSizeLarge
            visible: root.slide !== null
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Text {
                text: root.slide ? Math.round(root.slide.temperature) + "°F" : "..."
                font.family: Config.fontFamily
                font.bold: true
                font.pixelSize: 48
                color: Config.colText
            }

            Text {
                text: root.slide ? WeatherCodes.conditionText(root.slide.weatherCode) : ""
                font.family: Config.fontFamily
                font.pixelSize: root.captionFontSize
                color: Config.colSubtext
            }

            Text {
                text: root.slide ? "New snow (24h): " + root.slide.newSnow24h.toFixed(1) + "\"  ·  3-day: " + root.slide.newSnow3Day.toFixed(1) + "\"" : ""
                font.family: Config.fontFamily
                font.pixelSize: root.captionFontSize
                color: Config.colSubtext
            }

            Text {
                visible: root.slide !== null && root.slide.baseDepth !== null
                text: root.slide ? "Base: " + root.slide.baseDepth.toFixed(0) + "\"" + "  ·  Reported 24h: " + root.slide.reportedSnow24h.toFixed(0) + "\"" : ""
                font.family: Config.fontFamily
                font.pixelSize: root.captionFontSize
                color: Config.colSubtext
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.slide !== null && root.slide.forecast.length > 0
        spacing: Config.spacingSmall

        Repeater {
            model: root.slide ? root.slide.forecast : []

            delegate: ColumnLayout {
                required property var modelData

                Layout.fillWidth: true
                spacing: Config.appletSpacing

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: modelData.day
                    font.family: Config.fontFamily
                    font.pixelSize: root.captionFontSize
                    color: Config.colSubtext
                }

                IconImage {
                    Layout.alignment: Qt.AlignHCenter
                    source: Quickshell.iconPath(WeatherCodes.iconName(modelData.weatherCode), "weather-clear-symbolic")
                    implicitSize: Config.iconSizeMedium
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: modelData.high + "°/" + modelData.low + "°"
                    font.family: Config.fontFamily
                    font.pixelSize: root.captionFontSize
                    color: Config.colText
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: modelData.snowfall.toFixed(1) + "\""
                    font.family: Config.fontFamily
                    font.pixelSize: root.captionFontSize
                    color: Config.colAccent
                }
            }
        }
    }

    // Soaks up leftover height when the box is resized taller than the content needs,
    // so content stays pinned to the top instead of ColumnLayout spreading it out.
    Item {
        Layout.fillHeight: true
    }
}
