# Privacy

Running Overlay Studio processes source videos and FIT or GPX activity files that may contain
private location, health, device, timestamp, and training information.

## Local Processing

Source videos, FIT/GPX files, timeline edits, overlay layouts, preview frames, and
exported videos are processed locally on the Mac. The current application does
not include account login, cloud sync, advertising, analytics, telemetry
upload, or crash-reporting services.

Running Overlay Studio reads files selected by the user and writes project snapshots,
templates, diagnostics, and exported media only to locations selected by the
user or to documented local application storage.

Project files (`.roproj`) and project snapshots may contain:

- local media and asset paths, plus file bookmarks that let the app reopen
  those media files;
- parsed activity timestamps, GPS coordinates, and fitness metrics;
- timeline and overlay configuration;
- cached weather responses and resolved location labels.

Project files and snapshots do not contain OpenWeather API keys in current
versions. Treat them as private activity data unless they have been
intentionally sanitized.

While a project has unsaved changes, an autosave recovery copy with the same
contents as a project file is kept in the app's Application Support folder. It
is removed when the project is saved, another project is opened, a new project
is started, or the app quits after Save or Don't Save.

The Open Recent menu stores the paths and bookmarks of recently saved or
opened project files in the app's local user defaults. Clear Menu removes
them.

## Weather and Location Requests

Weather data is requested only when the user selects an API-backed Weather
overlay or triggers a weather refresh.

- Open-Meteo requests receive the selected activity's latitude and longitude,
  activity date, and requested weather fields.
- OpenWeather requests receive latitude, longitude, activity timestamp,
  requested units, and the user's OpenWeather API key.
- macOS geocoding services may be used to turn the selected activity's
  coordinates into a readable place name. Running Overlay Studio does not use macOS
  Location Services to request the Mac's current device location.

Source videos, preview frames, exported overlays, complete FIT/GPX files, heart-rate
streams, cadence, pace, power, and layout templates are not uploaded to the
weather providers by Running Overlay Studio.

Weather responses are cached in the Weather overlay configuration so preview
and export remain deterministic without repeated requests.

## Marketplace Requests

The Marketplace window downloads the public component and template catalog only from the
project's GitHub Pages origin
(`https://zijianwang90.github.io/running-overlay-marketplace/`). Requests are
made only while the Marketplace window is open: when it opens, when the user
presses Refresh, when it shows listing preview images, and when the user
installs a component or template.

- Requests contain no project, activity, video, location, health, or account
  data, and no cookies or credentials. GitHub receives the Mac's IP address
  and standard HTTP request headers, as with any web request.
- The last verified catalog, preview images, and installed components and
  templates are
  stored under `Application Support/RunningOverlay/Marketplace/` so the
  window and installed items keep working offline. Uninstalling removes an
  item from the library; deleting that folder removes everything. Templates
  applied or saved to My Templates are copied into the local template list
  and keep working after uninstall.
- Explicit file imports of components and templates never contact the
  Marketplace.
- **Prepare Submission…** builds a submission folder on this Mac and uploads
  nothing. It contains only the files listed in its review step: the chosen
  component or template, its license, credits, an optional design prompt the
  author typed and a thumbnail rendered from synthetic sample data or chosen
  by the author and re-encoded without metadata. It never includes the
  project, activity data, videos, bookmarks, API keys or AI chat history. A
  local check flags file paths, email addresses, key-like strings,
  coordinates and image metadata before export. The creator ID and display
  name are remembered in the app's local preferences.
- **Duplicate as Draft** and **Remix with AI…** copy an installed
  component into the local component drafts folder and record its origin
  (listing ID, version, name, creator and license) in `remixes.json` in the
  Marketplace folder, so a later submission credits the original. Remix with
  AI copies a starter prompt to the clipboard; the app sends nothing to any
  AI service.
- **Report a Problem…** opens the content repository's public issue form in
  the default browser, prefilled only with the listing's public ID and
  version. The app sends no report itself; whatever is typed into the form
  is public on GitHub.
- **Show Design Prompt** and **View JSON** read verified release files from
  the library or the trusted catalog origin.

## Credentials

The OpenWeather API key is stored as a generic password in the macOS Keychain.
It is not written to project settings, project snapshots, templates, logs, or
test fixtures.

When an older project snapshot containing an `openWeatherAPIKey` field is
opened, Running Overlay Studio migrates the value to Keychain. Saving the snapshot
again removes the legacy credential field.

## Public Issues and Contributions

Do not post private videos, FIT/GPX/TCX files, GPS traces, health metrics,
device identifiers, API keys, signing material, project snapshots, screenshots
with sensitive paths, or local preferences in public issues or pull requests.
Use synthetic or deliberately sanitized fixtures.

## Policy Changes

Any contribution that adds or changes network access, analytics, telemetry,
cloud sync, crash reporting, account behavior, credential storage, or user-data
retention must update this policy, user-facing documentation, tests, and the
open-source audit in the same pull request.
