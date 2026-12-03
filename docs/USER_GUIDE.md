# 日本鉄道 — User guide

## First launch
1. Open **Offline Downloads** and download your region (for example 北海道), or *Download all nationwide data*. With **Wi-Fi only** on, the app asks before using mobile data.
2. Optional: **Settings → ODPT API key** for Tokyo Metro live status (free; see API_SETUP.md).
3. Optional: on any station page, tap **Set as Home** to enable **Take Me Home**.

## Home
Shows the JST clock, date with weekday and Japanese era, holiday and day-type (平日 / 土曜 / 日曜・祝日), the search form, quick buttons (Take Me Home, Nearest Station, First/Last train, Voice), saved destinations and relevant disruptions. Weather warnings appear in their own box and are never treated as cancellations.

Change text size anywhere with the **Aa** button in the top bar.

## Searching
* Station search accepts 漢字, ひらがな, カタカナ, rōmaji (otaru / Otaru / ōtaru), English, station codes (S15) and voice.
* Stations with the same name (several 大沼) show their line and prefecture.
* Modes: Depart now, Depart at, Arrive by, First train, Last train. Add up to three **via** stations.
* **Direct only** is independent of category, so a direct Limited Express counts as direct.
* **More options:** presets (local only, Shinkansen only, exclude Shinkansen, avoid surcharges, airport only, sleeper only), max transfers, minimum transfer time, max fare.
* Results show the fastest, cheapest and simplest options in your highlight colours. You can sort them seven ways and compare them in a table.

## Status colours (always with text and icon)
LIVE · SCHEDULED · DELAYED · CANCELLED · ESTIMATED · OFFLINE · OUTDATED · UNAVAILABLE · SUSPENDED. Missing delay information **does not** mean on time.

## Last train
The app finds the last departure that **actually reaches your destination**, including transfers and arrivals after midnight. It warns about tight connections, arrivals after midnight, delay risk, and gaps in data coverage.

## Departure boards
A station-display style board with departures, arrivals or both, auto-scroll, a 30-second refresh, and an hour/date selector. Tap a train to see its full stopping pattern. Pass-through stations are shown only when the line order is known, and are never given invented times.

## Map
Railway lines drawn on black (official or neon colours). Station names appear at zoom 13 and above. You can filter by operator and show your GPS position. **Estimated trains** (the dashed ESTIMATED badge) are interpolated from timetables and are never presented as live positions.

## The Ticketed Passenger 旅のきっぷ
1. Open a journey and tap **Make my ticket**. Pick a style: Traditional, Kawaii, Neon, Shinkansen, Sleeper, Airport, Vintage, Seasonal or Minimalist.
2. The ticket shows every station (filter: all / stopping / transfer / remaining / completed), transfers with platforms and connection status, the fare breakdown, IC notes, and the data source.
3. **Start Journey** turns on Passenger Mode. The cartoon train follows **your own GPS position** along the route. In tunnels it switches to a timetable estimate and says so. You get reminders, transfer alerts and an approaching-destination alarm. Battery under 20 % switches to low-power tracking.
4. If a delay breaks a connection, alternatives appear. **Update ticket** keeps your original itinerary for comparison.
5. On arrival you see ご乗車ありがとうございます！ and hear an original chime. The ticket moves to **きっぷコレクション**, where you can add notes, the fare you paid and photos, and collect original commemorative stamps and statistics.
6. Export the ticket as PNG or PDF, or print it. Personal details are hidden automatically in exports. Every ticket says *Personal Railway Itinerary — Not Valid for Boarding*.

To open journeys straight into the ticket, turn on **Settings → Tickets → Use ticket as the main journey screen**.

## Backup & privacy
* **Settings → Backup:** export a JSON file of settings, favourites, journeys, history and tickets. *Restore* merges a backup without erasing anything.
* No account, analytics or ads. Location stays on the device.
