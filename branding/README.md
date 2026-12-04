# DeskLink — branded RustDesk kit

Your own remote-desktop product: RustDesk's proven client with your name, logo, colours and
Persian font, locked to your own server, plus a management panel (users, address book, devices, logs).

```
desklink-kit/
├── branding/
│   ├── brand.env              ← the only file you normally edit
│   ├── assets/logo.svg        ← your logo (square); fonts/ = Vazirmatn
│   ├── assets/generated/      ← icons built from the logo (make_icons.py)
│   ├── tools/apply_brand.py   ← applies brand.env to a RustDesk source tree
│   ├── tools/make_icons.py
│   └── ci/desklink-release.yml ← build + publish (copied to the "desklink" branch)
├── .github/workflows/desklink-brand.yml  ← run this one in GitHub Actions
└── server/                    ← install.sh, compose.yml, nginx, panel settings
```

Short version of the flow (a full step-by-step guide comes separately):

1. Server: copy `server/` to an Ubuntu server, `sudo ./install.sh rd.yourdomain.ir you@mail.com`.
   It prints `SERVER_HOST`, `SERVER_KEY`, `API_URL` and the panel admin password.
2. Fork https://github.com/rustdesk/rustdesk, add `branding/` and `.github/workflows/desklink-brand.yml`
   to the fork's default branch, and fill in `branding/brand.env`.
3. Add repository secrets: `DESKLINK_PAT` (required), and the four `ANDROID_*` signing secrets for an installable APK.
4. Actions → "DeskLink - brand and build" → Run. The files appear under Releases as `DeskLink-…`.

What the branding changes:
- the app name everywhere (window, tray, Windows service, install folder, file properties, Android label);
- icons, header logo, brand colours, Vazirmatn UI font, Persian as the default language;
- server, key and API address built in and locked; RustDesk update prompts disabled.

Licences: RustDesk is AGPL-3.0, so keep your fork's source public. rdpanel is MIT,
Vazirmatn is OFL-1.1 (licence file shipped alongside the font).
