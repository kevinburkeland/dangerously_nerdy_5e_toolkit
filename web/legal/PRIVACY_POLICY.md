# Privacy Policy

**Last Updated:** November 26, 2026

**DangerouslyNerdy 5e Toolkit** ("we", "us", "our", or the "Application") is committed to protecting user privacy. This Privacy Policy explains how data is handled when you access and use our web application at 5e.dangerouslynerdy.com. The Application is only offered as a web app; there is no Android or iOS app.

---

## 1. Overview & Data Minimization Principle
DangerouslyNerdy 5e Toolkit is designed around the principle of strict data minimization. We **do not** require user registration, account creation, passwords, or personal identifying information (PII) to access any feature of the application.

---

## 2. Information We Handle

### A. On your device
- **What is stored:** your campaigns, characters, homebrew content, map images, dice presets and app settings.
- **Where:** only in your browser's storage on your device (IndexedDB and LocalStorage).
- **Transmission:** this data only leaves your device when you share it in a room (section B).

### B. Shared rooms (Google Firebase Cloud Firestore)
When you create or join a room, the app uses Cloud Firestore to keep the room working:
- **The room record:** the room code, campaign name, the ruleset, a one-way hash of the DM's host key, and when the room was created and last used. Rooms used with earlier versions of the app may still hold player names, coin totals and copies of the characters players linked to them. These copies are no longer updated, and the DM's device deletes them the next time the DM opens the room.
- **Connection setup:** short messages that let devices connect to each other directly (WebRTC).
- **Relay:** if two devices can't connect directly, campaign updates and dice rolls are relayed through Firestore instead.
- **Party records from earlier versions:** rooms used with earlier versions of the app may still hold a copy of the shared loot list and the party event log. These copies are no longer updated. Each device reads them once to move them into the campaign, and the DM's device deletes them the next time the DM opens the room.

Map images are sent directly between devices and are never stored in Firestore. Anyone who has a room's code can read that room's records, so share codes only with your group. There are no accounts, and nothing in a room is linked to your identity unless you type it in (for example as a character or display name).

Character status (such as hit points, armor class, conditions and spell slots) is sent directly between the devices in a room, as part of the shared campaign. A device that is alone shows the last status it received.

The shared loot list and the party event log are sent directly between the devices in a room, as part of the shared campaign. A campaign keeps at most 200 loot items and the newest 200 events. A device that is alone shows the last copy it received.

Dice rolls are sent directly between the devices in a room. A device that joins later gets the recent rolls (at most the last 100, from the last 24 hours) from the other devices, not from Firestore. Dice rolls stored by earlier versions of the app carry an expiry time 24 hours after they were made.

**How long it is kept:** relay messages, including relayed dice rolls, carry an expiry time one hour after they are sent. Connection set-up messages (which contain the IP addresses your browser uses for direct connections) carry an expiry time ten minutes after they are sent. Room records are not deleted automatically today. Copies from earlier versions are deleted by the DM's device as described above; in a room whose DM never opens it again, they stay until they are removed by hand.

### C. Loading and using the app
These services see your IP address and basic browser information (such as the user agent) when your browser talks to them. We do not receive or keep these logs ourselves.
- **Hosting (Google Firebase Hosting):** serves the app's files to your browser.
- **App engine files and fonts (Google, `gstatic.com`):** the app's graphics engine and fallback fonts are downloaded from Google's servers when the app loads.
- **Abuse protection (Google Firebase App Check with reCAPTCHA Enterprise):** when the app starts, reCAPTCHA checks that the shared room database is being used by a real browser running this app and not by a bot. To do this, Google collects browser and device signals and may set its own cookie. This site is protected by reCAPTCHA and the Google [Privacy Policy](https://policies.google.com/privacy) and [Terms of Service](https://policies.google.com/terms) apply.
- **Direct connections (WebRTC):** to connect devices in a room directly, the app asks public connection-helper (STUN) servers run by Google (`stun.l.google.com`) and Cloudflare (`stun.cloudflare.com`) for your public IP address. The other devices in a room you join can also see your IP address, because that is how direct connections work.
- **Homebrew import from GitHub (only if you use it):** when you import homebrew from a GitHub repository, your browser downloads it from GitHub (`api.github.com` and `raw.githubusercontent.com`).

### D. Analytics, Tracking & Crash Reports
- **No Analytics or Crash Reports:** The app sends no analytics, usage statistics or crash reports.
- **No Tracking Cookies:** We **do not** use tracking cookies, advertising IDs, or cross-site tracking technologies. The only third-party cookie is the reCAPTCHA security cookie described in section C.
- **No Third-Party Ad Networks:** We do not partner with or serve third-party advertisements.

---

## 3. Global Privacy Regulation Compliance

### A. EU / UK General Data Protection Regulation (GDPR)
- **Legal Basis for Processing:** Processing of shared room records is strictly based on contractual necessity to fulfill your request to join a shared room (Art. 6(1)(b) GDPR). Abuse protection (reCAPTCHA) and the network data needed to serve the app and connect devices are based on our legitimate interest in keeping the service secure and working (Art. 6(1)(f) GDPR).
- **Data Subject Rights:** Because we do not collect personal identifiers, emails, or user accounts, we do not store identifiable personal data. IP addresses and browser signals are handled by the providers listed in section 4 under their own privacy policies. You retain total control over your local browser data and can erase all local presets at any time by clearing your browser cache.

### B. California Consumer Privacy Act (CCPA / CPRA)
- **Do Not Sell or Share Personal Information:** We **do not sell** or share personal information with third parties for monetary or other valuable consideration.
- **Right to Delete:** Users may clear their local browser storage at any time to delete locally stored custom presets.

---

## 4. Third-Party Infrastructure Services
- **Google Firebase / Cloud Firestore:** stores the shared room records described in section 2B. Data is encrypted in transit.
- **Google Firebase Hosting:** serves the app (section 2C).
- **Google (`gstatic.com`):** serves the app's graphics engine files and fonts (section 2C).
- **Google Firebase App Check with reCAPTCHA Enterprise:** abuse protection (section 2C).
- **Google and Cloudflare STUN servers:** help devices find each other for direct connections (section 2C).
- **GitHub:** only when you import homebrew from a GitHub repository (section 2C).

Firestore collections used: `rooms`, `hostProof`, `nodes`, `signals`, `relay_messages`, `loot`, `events`.

---

## 5. Security
We implement industry-standard encryption protocols (HTTPS, TLS) to protect data in transit. However, no internet transmission is 100% secure, and users participate in shared public room feeds at their own risk.

---

## 6. Changes to This Privacy Policy
We may update this Privacy Policy periodically. The "Last Updated" timestamp at the top of this document indicates the effective date of any modifications.

---

## 7. Contact Information
For privacy inquiries or technical questions regarding this policy, please open an issue in the official application source repository or contact the maintainer at `kevin@burke.land`.
