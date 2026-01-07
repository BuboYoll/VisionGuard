//
//  SunCalculator.swift
//  VisionGuard
//
//  护眼卫士 - 日出日落时间计算器
//
//  基于NOAA太阳计算器算法
//  参考: https://gml.noaa.gov/grad/solcalc/calcdetails.html
//
//  算法说明:
//  1. 计算儒略日(Julian Day)
//  2. 计算儒略世纪(Julian Century)
//  3. 计算太阳几何平黄经(Geometric Mean Longitude)
//  4. 计算太阳几何平近点角(Geometric Mean Anomaly)
//  5. 计算地球轨道离心率(Eccentricity of Earth's Orbit)
//  6. 计算太阳中心方程(Sun's Equation of Center)
//  7. 计算太阳真黄经(Sun's True Longitude)
//  8. 计算太阳视黄经(Sun's Apparent Longitude)
//  9. 计算黄赤交角(Mean Obliquity of Ecliptic)
//  10. 计算太阳赤纬(Sun's Declination)
//  11. 计算时差(Equation of Time)
//  12. 计算日出日落时角(Hour Angle)
//  13. 转换为当地时间
//
//  使用方法:
//  let result = SunCalculator.calculateSunriseSunset(latitude: 39.9, longitude: 116.4, date: Date())
//  print("日出: \(result.sunrise), 日落: \(result.sunset)")
//

import Foundation

/// 太阳位置计算结果
struct SunTimes {
    let sunrise: Date?
    let sunset: Date?
    let solarNoon: Date?
    let dayLength: TimeInterval?
}

/// 日出日落计算器
enum SunCalculator {
    // MARK: - Constants

    /// 太阳高度角用于日出日落计算（考虑大气折射）
    /// 标准值: -0.833度（太阳中心在地平线下0.833度时为日出/日落）
    private static let sunriseZenith: Double = 90.833

    // MARK: - Public Methods

    /// 计算指定位置和日期的日出日落时间
    /// - Parameters:
    ///   - latitude: 纬度（-90 到 90，北纬为正）
    ///   - longitude: 经度（-180 到 180，东经为正）
    ///   - date: 日期
    /// - Returns: 包含日出、日落、正午时间和日照时长的结构
    static func calculateSunriseSunset(latitude: Double, longitude: Double, date: Date) -> SunTimes {
        let calendar = Calendar.current
        let timezone = TimeZone.current

        // Get day of year
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? 1

        // Get year
        let year = calendar.component(.year, from: date)

        // Calculate Julian Day
        let julianDay = calculateJulianDay(year: year, month: calendar.component(.month, from: date), day: calendar.component(.day, from: date))

        // Julian Century
        let julianCentury = (julianDay - 2451545.0) / 36525.0

        // Calculate solar parameters
        let geomMeanLongSun = mod(280.46646 + julianCentury * (36000.76983 + 0.0003032 * julianCentury), 360)
        let geomMeanAnomSun = 357.52911 + julianCentury * (35999.05029 - 0.0001537 * julianCentury)
        let eccentEarthOrbit = 0.016708634 - julianCentury * (0.000042037 + 0.0000001267 * julianCentury)

        let sunEqOfCtr = sin(radians(geomMeanAnomSun)) * (1.914602 - julianCentury * (0.004817 + 0.000014 * julianCentury))
            + sin(radians(2 * geomMeanAnomSun)) * (0.019993 - 0.000101 * julianCentury)
            + sin(radians(3 * geomMeanAnomSun)) * 0.000289

        let sunTrueLong = geomMeanLongSun + sunEqOfCtr
        let sunAppLong = sunTrueLong - 0.00569 - 0.00478 * sin(radians(125.04 - 1934.136 * julianCentury))

        let meanObliqEcliptic = 23 + (26 + ((21.448 - julianCentury * (46.815 + julianCentury * (0.00059 - julianCentury * 0.001813)))) / 60) / 60
        let obliqCorr = meanObliqEcliptic + 0.00256 * cos(radians(125.04 - 1934.136 * julianCentury))

        let sunDeclination = degrees(asin(sin(radians(obliqCorr)) * sin(radians(sunAppLong))))

        let varY = tan(radians(obliqCorr / 2)) * tan(radians(obliqCorr / 2))
        let eqOfTime = 4 * degrees(
            varY * sin(2 * radians(geomMeanLongSun))
            - 2 * eccentEarthOrbit * sin(radians(geomMeanAnomSun))
            + 4 * eccentEarthOrbit * varY * sin(radians(geomMeanAnomSun)) * cos(2 * radians(geomMeanLongSun))
            - 0.5 * varY * varY * sin(4 * radians(geomMeanLongSun))
            - 1.25 * eccentEarthOrbit * eccentEarthOrbit * sin(2 * radians(geomMeanAnomSun))
        )

        // Calculate hour angle for sunrise/sunset
        let cosHourAngle = (cos(radians(sunriseZenith)) / (cos(radians(latitude)) * cos(radians(sunDeclination))))
            - tan(radians(latitude)) * tan(radians(sunDeclination))

        // Check if sun rises/sets at this location on this date
        guard cosHourAngle >= -1 && cosHourAngle <= 1 else {
            // Polar day or polar night
            return SunTimes(sunrise: nil, sunset: nil, solarNoon: nil, dayLength: cosHourAngle > 1 ? 0 : 24 * 3600)
        }

        let hourAngle = degrees(acos(cosHourAngle))

        // Calculate solar noon (minutes from midnight UTC)
        let solarNoonMinutes = (720 - 4 * longitude - eqOfTime)

        // Timezone offset in minutes
        let timezoneOffsetMinutes = Double(timezone.secondsFromGMT(for: date)) / 60.0

        // Sunrise and sunset in minutes from midnight local time
        let sunriseMinutes = solarNoonMinutes - hourAngle * 4 + timezoneOffsetMinutes
        let sunsetMinutes = solarNoonMinutes + hourAngle * 4 + timezoneOffsetMinutes
        let solarNoonLocal = solarNoonMinutes + timezoneOffsetMinutes

        // Convert to Date objects
        let startOfDay = calendar.startOfDay(for: date)

        let sunrise = calendar.date(byAdding: .second, value: Int(sunriseMinutes * 60), to: startOfDay)
        let sunset = calendar.date(byAdding: .second, value: Int(sunsetMinutes * 60), to: startOfDay)
        let solarNoon = calendar.date(byAdding: .second, value: Int(solarNoonLocal * 60), to: startOfDay)

        let dayLength = (sunsetMinutes - sunriseMinutes) * 60 // in seconds

        return SunTimes(
            sunrise: sunrise,
            sunset: sunset,
            solarNoon: solarNoon,
            dayLength: dayLength
        )
    }

    /// 计算民用曙光/暮光时间（太阳在地平线下6度）
    static func calculateCivilTwilight(latitude: Double, longitude: Double, date: Date) -> (dawn: Date?, dusk: Date?) {
        return calculateTwilight(latitude: latitude, longitude: longitude, date: date, zenith: 96.0)
    }

    /// 计算航海曙光/暮光时间（太阳在地平线下12度）
    static func calculateNauticalTwilight(latitude: Double, longitude: Double, date: Date) -> (dawn: Date?, dusk: Date?) {
        return calculateTwilight(latitude: latitude, longitude: longitude, date: date, zenith: 102.0)
    }

    /// 计算天文曙光/暮光时间（太阳在地平线下18度）
    static func calculateAstronomicalTwilight(latitude: Double, longitude: Double, date: Date) -> (dawn: Date?, dusk: Date?) {
        return calculateTwilight(latitude: latitude, longitude: longitude, date: date, zenith: 108.0)
    }

    // MARK: - Private Methods

    private static func calculateTwilight(latitude: Double, longitude: Double, date: Date, zenith: Double) -> (dawn: Date?, dusk: Date?) {
        let calendar = Calendar.current
        let timezone = TimeZone.current

        let year = calendar.component(.year, from: date)
        let julianDay = calculateJulianDay(year: year, month: calendar.component(.month, from: date), day: calendar.component(.day, from: date))
        let julianCentury = (julianDay - 2451545.0) / 36525.0

        let geomMeanLongSun = mod(280.46646 + julianCentury * (36000.76983 + 0.0003032 * julianCentury), 360)
        let geomMeanAnomSun = 357.52911 + julianCentury * (35999.05029 - 0.0001537 * julianCentury)
        let eccentEarthOrbit = 0.016708634 - julianCentury * (0.000042037 + 0.0000001267 * julianCentury)

        let sunEqOfCtr = sin(radians(geomMeanAnomSun)) * (1.914602 - julianCentury * (0.004817 + 0.000014 * julianCentury))
            + sin(radians(2 * geomMeanAnomSun)) * (0.019993 - 0.000101 * julianCentury)
            + sin(radians(3 * geomMeanAnomSun)) * 0.000289

        let sunTrueLong = geomMeanLongSun + sunEqOfCtr
        let sunAppLong = sunTrueLong - 0.00569 - 0.00478 * sin(radians(125.04 - 1934.136 * julianCentury))

        let meanObliqEcliptic = 23 + (26 + ((21.448 - julianCentury * (46.815 + julianCentury * (0.00059 - julianCentury * 0.001813)))) / 60) / 60
        let obliqCorr = meanObliqEcliptic + 0.00256 * cos(radians(125.04 - 1934.136 * julianCentury))

        let sunDeclination = degrees(asin(sin(radians(obliqCorr)) * sin(radians(sunAppLong))))

        let varY = tan(radians(obliqCorr / 2)) * tan(radians(obliqCorr / 2))
        let eqOfTime = 4 * degrees(
            varY * sin(2 * radians(geomMeanLongSun))
            - 2 * eccentEarthOrbit * sin(radians(geomMeanAnomSun))
            + 4 * eccentEarthOrbit * varY * sin(radians(geomMeanAnomSun)) * cos(2 * radians(geomMeanLongSun))
            - 0.5 * varY * varY * sin(4 * radians(geomMeanLongSun))
            - 1.25 * eccentEarthOrbit * eccentEarthOrbit * sin(2 * radians(geomMeanAnomSun))
        )

        let cosHourAngle = (cos(radians(zenith)) / (cos(radians(latitude)) * cos(radians(sunDeclination))))
            - tan(radians(latitude)) * tan(radians(sunDeclination))

        guard cosHourAngle >= -1 && cosHourAngle <= 1 else {
            return (dawn: nil, dusk: nil)
        }

        let hourAngle = degrees(acos(cosHourAngle))
        let solarNoonMinutes = (720 - 4 * longitude - eqOfTime)
        let timezoneOffsetMinutes = Double(timezone.secondsFromGMT(for: date)) / 60.0

        let dawnMinutes = solarNoonMinutes - hourAngle * 4 + timezoneOffsetMinutes
        let duskMinutes = solarNoonMinutes + hourAngle * 4 + timezoneOffsetMinutes

        let startOfDay = calendar.startOfDay(for: date)
        let dawn = calendar.date(byAdding: .second, value: Int(dawnMinutes * 60), to: startOfDay)
        let dusk = calendar.date(byAdding: .second, value: Int(duskMinutes * 60), to: startOfDay)

        return (dawn: dawn, dusk: dusk)
    }

    /// 计算儒略日
    private static func calculateJulianDay(year: Int, month: Int, day: Int) -> Double {
        var y = year
        var m = month

        if m <= 2 {
            y -= 1
            m += 12
        }

        let a = y / 100
        let b = 2 - a + a / 4

        return Double(Int(365.25 * Double(y + 4716))) + Double(Int(30.6001 * Double(m + 1))) + Double(day) + Double(b) - 1524.5
    }

    /// 角度转弧度
    private static func radians(_ degrees: Double) -> Double {
        return degrees * .pi / 180.0
    }

    /// 弧度转角度
    private static func degrees(_ radians: Double) -> Double {
        return radians * 180.0 / .pi
    }

    /// 取模运算（确保结果为正）
    private static func mod(_ a: Double, _ b: Double) -> Double {
        return a - b * floor(a / b)
    }
}
