# Air Quality Data Sources

Verified on **2026-11-28** from macOS 26.7.3 using direct `URLSession` / `curl` requests (Iranian endpoints reached directly; international endpoints routed via system proxy settings when configured).

---

## 1. Tehran — Tehran Air Quality Control Company (AQCC)

Base URL: `https://airnow.tehran.ir` (ASP.NET WebForms, Persian HTML + WebMethod JSON endpoints)

### 1.1 Main Dashboard (`GET https://airnow.tehran.ir/home/home.aspx`)

- **Method:** `GET`
- **Format:** UTF-8 HTML (`text/html; charset=utf-8`)
- **Key Element IDs:**
  - `ContentPlaceHolder1_lblAqi3h`: Current city index ("شاخص هم اکنون", 12h weighted average emphasizing the latest 3 hours). Sample value on 2026-11-28: `98`.
  - `ContentPlaceHolder1_lblAqi3hDesc`: Persian band label + dominant pollutant (`قابل قبول آلاینده: PM2.5`).
  - `ContentPlaceHolder1_lblAqi24h`: Official 24-hour average index ("شاخص 24 ساعت گذشته", 11:00 yesterday to 11:00 today). Sample value on 2026-11-28: `101`.
  - `ContentPlaceHolder1_lblAqi24hDesc`: Persian band label + dominant pollutant (`ناسالم برای گروه‌های حساس آلاینده: PM2.5`, containing nested `<small>...</small>`).
  - `lblDate`: Jalali date string (`شنبه 1405/09/07`), Tehran time (`Asia/Tehran`, UTC+03:30).
- **Embedded Highcharts Series:**
  - `chartAQI_container`: 48-hour hourly city AQI time series (`49` points). Each entry has `{ y: <AQI>, color: '<name>', x: Date.parse('MM/dd/yyyy HH:mm:ss') }`.
    - **Timezone quirk (verified in `/Scripts/DateConv.js`):** The ASP.NET backend shifts the timestamp string forward by `+03:30` so that browser `Date.parse(...)` in Tehran (`+03:30`) followed by `date.getUTCHours()` displays Tehran wall-clock time. For example, `'11/28/2026 15:30:00'` represents `2026-11-28 12:00:00 +03:30`.
  - `chart_container`: Yesterday vs. today 24h AQI sub-indices ordered `[CO, O3, NO2, SO2, PM10, PM2.5]`. Sample `"امروز"` values: `[48, 19, 73, 34, 101, 68]`.
- **Forecast Notes:**
  - `TomorrowMap` and `https://apfs.tehran.ir` render CAMx air quality forecast contour overlays as PNG images (`https://apfs.tehran.ir/Postprocessing_output_cropped/CAMx/<YYYYMMDD>00/contours/D+1/PM25_d03_lay0_AQI_<YYYYMMDD>08.png`) rather than a public machine-readable numeric AQI forecast. `tomorrowForecast` is therefore omitted (`nil`) for Tehran AQCC.

### 1.2 City Pollutant Breakdown (`GET https://airnow.tehran.ir/home/OnlineAQI.aspx`)

- **Method:** `GET`
- **Key Element IDs:** `ContentPlaceHolder1_OnlineDetail{CO,O3,NO2,SO2,PM2_5,PM10}_{lblCurrent,lblMin,lblMax}`
- **Values:** Live AQI sub-indices for Tehran city average (not µg/m³ concentrations). Sample values on 2026-11-28:
  - `PM2.5`: current `98`, min `55`, max `115`
  - `PM10`: current `73`, min `45`, max `75`
  - `NO2`: current `64`, min `25`, max `64`
  - `CO`: current `26`, min `13`, max `52`
  - `SO2`: current `26`, min `9`, max `26`
  - `O3`: current `17`, min `9`, max `29`

### 1.3 Per-Station Live AQI & Coordinates (`POST https://airnow.tehran.ir/home/OnlineAQI.aspx/GetPointList`)

- **Method:** `POST` (ASP.NET WebMethod discovered in `/Scripts/TMIMap.js`)
- **Headers:** `Content-Type: application/json; charset=utf-8`, `Accept: application/json`
- **Request Body:**
  ```json
  {"SId":"1","Culture":"fa-IR","Gas":"","hasDOE":"true","hasAQC":"true"}
  ```
  - `Culture`: `"fa-IR"` for Persian station names or `"en-US"` for English station names.
  - `Gas`: `""` (or `"PM2_5"`) for overall station AQI and dominant pollutant, or `"PM10"`, `"CO"`, `"O3"`, `"NO2"`, `"SO2"` for per-station pollutant sub-indices.
- **Response Shape:** `{"d": "<JSON stringified array>"}` where the inner array contains objects:
  ```json
  {"Name":"شریف.منطقه2","Lat":"35.70227","Lng":"51.35094","Value":"117","HasPM":true,"Pollution":"PM 2.5","Gas":"PM2_5"}
  ```
- Returned `24` active stations across Tehran (AQCC and Tehran DOE stations) on 2026-11-28.

---

## 2. Other Iranian Cities — Department of Environment (DOE AQMS)

Base SPA URL: `https://aqms.doe.ir/App/` (Angular bundle `main.b0291690947e28d5d462.js`)  
Backend Service Base: `https://aqms.doe.ir/Service`

Note: `https://aqms.doe.ir/` redirects with `?AspxAutoDetectCookieSupport=1`, whereas the Angular SPA communicates directly with JSON endpoints under `/Service/api/` using an anonymous guest OAuth2 bearer token.

### 2.1 Guest Token (`POST https://aqms.doe.ir/Service/api/webapp_login/`)

- **Method:** `POST`
- **Headers:** `Accept: application/json`, `Content-Type: application/x-www-form-urlencoded`
- **Body:** `grant_type=password` (no user credentials required for read-only public guest access)
- **Response:**
  ```json
  {
    "access_token": "...",
    "token_type": "bearer",
    "expires_in": 1799
  }
  ```
- Token expires after ~30 minutes (`1799` seconds) and is refreshed automatically or on HTTP `401`.

### 2.2 Provinces & Regions (`GET https://aqms.doe.ir/Service/api/v1/Region/Get/?StateId=<id>`)

- **Auth:** `Authorization: Bearer <token>`
- **Response:** JSON array of `{ regionId, regionName_En, regionName_Fa, stateId }`.
- Covers 31 provinces (`stateId` `1...31`, 259 regions total). Provincial capitals share `regionId == stateId` (e.g., `6` = Isfahan, `8` = Mashhad, `7` = Karaj, `5` = Shiraz, `4` = Tabriz, `9` = Ahvaz, `22` = Qom).

### 2.3 Stations (`GET https://aqms.doe.ir/Service/api/v2/Station/GetStationsByStateId/?StateId=<id>`)

- **Auth:** `Authorization: Bearer <token>`
- **Response:** JSON array of `{ stationId, stationName_En, stationName_Fa, latitude, longitude, stateId, ownerId }`.
- Covers 440 stations across Iran (439 with valid coordinates).

### 2.4 Live & Daily AQI (`GET https://aqms.doe.ir/Service/api/v2/AQI/Get/?StateId=<id>`)

- **Auth:** `Authorization: Bearer <token>`
- **Response:** JSON array of rows:
  ```json
  {
    "id": 40240434,
    "stateId": 6,
    "regionId": 6,
    "stationId": -6,
    "co": 25.0,
    "o3": 11.0,
    "nO2": 58.0,
    "sO2": 18.0,
    "pM10": 86.0,
    "pM2_5": 147.0,
    "aqi": 147.0,
    "aqI11": 133.0,
    "aqI11_Last": 100.0,
    "date": "2026-11-28T12:00:00"
  }
  ```
- **Field Semantics (verified in `main.*.js` `dataSourceTimeGuidance`):**
  - `stationId == -stateId`: Aggregate reading for the city/region (`regionId`).
  - `stationId > 0`: Individual monitoring station reading.
  - `aqi`: "هم‌اکنون" (Now) — 12-hour concentration-weighted average ending at `date` (`Asia/Tehran`).
  - `aqI11`: "امروز" (Today) — official 24-hour average from 11:00 yesterday to 11:00 today.
  - `aqI11_Last`: "دیروز" (Yesterday) — official 24-hour average from 11:00 two days ago to 11:00 yesterday.
  - `co`, `o3`, `nO2`, `sO2`, `pM10`, `pM2_5`: US EPA AQI sub-indices.
- **Fallback Policy:** When a non-Tehran Iranian city has no live DOE reading (`aqi == nil` and `aqI11 == nil` for both region and region stations, as observed for Shiraz on 2026-11-28) or DOE is unreachable, Hava falls back to Open-Meteo and clearly labels the reading as a **model estimate, not official station data**.

---

## 3. International & Fallback — Open-Meteo Air Quality API

- **URL:** `https://air-quality-api.open-meteo.com/v1/air-quality`
- **Method:** `GET` (no API key required)
- **Query Parameters:**
  - `latitude`, `longitude`
  - `current=us_aqi,pm2_5,pm10,ozone,nitrogen_dioxide,sulphur_dioxide,carbon_monoxide`
  - `hourly=us_aqi,pm2_5`
  - `timezone=auto`
  - `past_days=1`
  - `forecast_days=2`
- **Response Fields:**
  - `utc_offset_seconds`: Offset from UTC for interpreting `current.time` and `hourly.time` (`yyyy-MM-dd'T'HH:mm`).
  - `current`: Current `us_aqi` and pollutant concentrations in `µg/m³` (`current_units`). Sample for Paris on 2026-11-28 (`2026-11-28T10:00`): `us_aqi = 80`, `pm2_5 = 23.2 µg/m³`, `pm10 = 26.0 µg/m³`, `ozone = 7.0 µg/m³`, `nitrogen_dioxide = 31.9 µg/m³`, `sulphur_dioxide = 4.3 µg/m³`, `carbon_monoxide = 350.0 µg/m³`.
  - `hourly`: 72 hourly points (`yesterday 00:00` through `tomorrow 23:00`).
- **Derived Calculations:**
  - **Today's average:** Arithmetic mean of non-null `hourly.us_aqi` values from `00:00` of `current.time`'s local calendar day up to `current.time`.
  - **Tomorrow's forecast:** Arithmetic mean and max of non-null `hourly.us_aqi` values for the next local calendar day.
  - **Labeling:** Always presented as **model data, not station data** (and inside Iran as **estimate, not official**).
