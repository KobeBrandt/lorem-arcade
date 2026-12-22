# Fallback fonts for the web build

Roboto has no `★`, `→` and `▸`. Flutter then asks for a Noto font at the
exact path below, normally from fonts.gstatic.com. `flutter_bootstrap.js`
points it here instead, so the browser version contacts no other company.

The paths come from the Flutter engine and can change with a new Flutter
version; `npm run build:app` in `website/` fails when they do. Then download
the new path from `https://fonts.gstatic.com/s/<path>`.

Noto Sans Symbols and Noto Sans Symbols 2 are under the
[SIL Open Font License 1.1](https://openfontlicense.org).
