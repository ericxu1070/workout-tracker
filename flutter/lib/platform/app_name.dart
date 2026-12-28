/// The app's name, which `main` reads from the bundled `app.properties`, the
/// file that names the app on both phones.
late String appName;

/// The `APP_NAME` that [properties] holds.
String appNameIn(String properties) => RegExp(
  r'^APP_NAME *=(.*)$',
  multiLine: true,
).firstMatch(properties)![1]!.trim();
