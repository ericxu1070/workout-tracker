# Release the app

A tag builds and publishes an Android release. There is no iOS release.

## Release a version

1. Write the notes in `docs/release-notes/<tag>.md`. Without that file, the notes are only the app's name and the tag.
2. Push a tag that starts with `v`, on the commit to release:

   ```bash
   git tag v4.2.0 origin/main && git push origin v4.2.0
   ```

`.github/workflows/release.yml` then builds the signed APK, checks its app ID and key against `flutter/app.properties`, and publishes a GitHub Release. In this repo, `tools/check-server.sh` first checks the four [server values](#use-your-own-server): each must have the right form, and the server must accept the key. A wrong value stops the release. A fork skips this check.

## Keep the signing key

> [!WARNING]
> Back up your signing key. If you lose it, every user must uninstall the app to update.

The key is never in the repo. The release reads it from four Actions secrets:

| Secret | Value |
|---|---|
| `RELEASE_KEYSTORE_BASE64` | The keystore file, in base64 |
| `RELEASE_KEYSTORE_PASSWORD` | The keystore's password |
| `RELEASE_KEY_ALIAS` | The key's alias |
| `RELEASE_KEY_PASSWORD` | The key's password |

## Release a fork

A fork is its own app, with its own ID, name, signing key and, if you want accounts, its own server.

1. Edit `flutter/app.properties`:

   | Name | Value |
   |---|---|
   | `APP_ID` | The app ID on Android |
   | `IOS_APP_ID` | The app ID on iOS |
   | `APP_NAME` | The name under the icon, in the app's own texts and in the release's title |
   | `APK_NAME` | The start of the release file's name |
   | `RELEASE_CERT_SHA256` | Your key's SHA-256 fingerprint, in lowercase without colons. `apksigner verify --print-certs <apk>` prints it for an APK signed with your key. |

2. Add your key as the four [secrets](#keep-the-signing-key).
3. Turn on workflows in the fork's **Actions** tab. GitHub turns them off in a new fork.
4. [Push a tag](#release-a-version).

## Use your own server

Sign-in, backups and friends need a Supabase project and Google client IDs. To use yours, set these Actions variables:

| Variable | Value |
|---|---|
| `SUPABASE_URL` | Your project's URL |
| `SUPABASE_KEY` | Your project's publishable key |
| `GOOGLE_CLIENT_ID` | Your Google client ID for Android sign-in |
| `GOOGLE_IOS_CLIENT_ID` | Your Google client ID for iOS |

Without them, the release hides sign-in, backups and friends, and never contacts our server. The database schema is not in this repo.

A release build on your own machine takes the same four values as `--dart-define=<name>=<value>`.

A debug build talks to a local Supabase stack, whose address you can change with `--dart-define=SUPABASE_DEBUG_URL=<url>`. It signs in with our Google client IDs unless you pass your own.
