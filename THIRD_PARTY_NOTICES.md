# Third-party notices

The [Histae source-access terms](LICENSE.md) apply to original Histae materials. Dependencies, SDKs and
fonts keep their upstream licenses and terms.

## Fonts and SDKs

The app bundles Inter and Source Serif 4 under the SIL Open Font License 1.1. Their upstream texts are
available at [Inter OFL](assets/fonts/inter/OFL.txt) and
[Source Serif 4 OFL](assets/fonts/source_serif_4/OFL.txt). Bootstrap registers these texts in Flutter's
license registry. Preserve that registration and Flutter's generated license data in release builds.

DM Serif Display is no longer bundled. Its [OFL text](assets/fonts/dm_serif_display/OFL.txt) is retained
as a historical notice. The dated inventory also contains Cupertino Icons, which is no longer a
dependency.

Flutter and its SDK packages retain the Flutter BSD license. The Android update integration uses
`com.google.android.play:app-update:2.1.0` under the
[Play Core SDK terms](https://developer.android.com/guide/playcore/license).

## Inventory and releases

[THIRD_PARTY_LICENSES.json](THIRD_PARTY_LICENSES.json) records 135 resolved package-version entries
reviewed on 2026-10-23. The snapshot includes build, test and optional platform dependencies. For
example, the resolved desktop packages `dbus`, `geoclue` and `gsettings` declare MPL-2.0. Check the
shipped artifacts before drawing conclusions from the resolved tree.

When updating a dependency or preparing a release, review the actual versions in `pubspec.lock` and the
native components packaged by Gradle and Xcode. Keep the upstream license texts, copyright lines and
attribution required by the shipped components. Check source-availability terms where they apply. Record
native SDK terms and distribution obligations separately when they fall outside the Dart inventory.
