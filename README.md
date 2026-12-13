# WakeUp — Wake-on-LAN for your HP laptop

Turn on your HP laptop (Windows 11) from your Android phone — from the same
WiFi, or from anywhere in the world (Kampala → anywhere).

```
auto start/
├── wakeup/                  Flutter app (Android)
│   ├── lib/                 App source code
│   └── android/             Android project
├── relay/
│   └── wol_relay.py         Option B: remote wake relay server (Python, no deps)
└── README.md                This file
```

---

## 1. Laptop setup (do this ONCE, on the HP laptop)

**Fast path:** copy `laptop_setup.ps1` to the laptop and run it as
Administrator — it disables Fast Startup, enables wake-on-magic-packet on all
NICs, and prints your MAC/IP ready to paste into the app. The **only** manual
step left is the BIOS (F10 at boot), which cannot be scripted.

```powershell
# On the HP laptop, elevated PowerShell:
powershell -ExecutionPolicy Bypass -File laptop_setup.ps1
```

You need three things enabled: **BIOS WoL**, **Windows NIC WoL settings**, and
**Fast Startup OFF**. Then note the **MAC address** and **IP**.

### 1a. BIOS — enable Wake-on-LAN (MANUAL, ~2 min)

1. Shut down the laptop **completely** (not sleep).
2. Press the power button and immediately tap **F10** repeatedly until the
   BIOS Setup screen appears.
3. Go to **Advanced → Power-On Options** (on some HP BIOSes it's under
   **Advanced → Built-in Device Options** or **Power Management**).
4. Enable:
   - **Wake on LAN** (sometimes "PME Event Wake Up")
   - **Wake on Wireless LAN** / **WoWLAN** — enable this too, you use WiFi
5. Press **F10** → **Yes** to save and exit.

### 1b–1d. Windows settings + MAC/IP — AUTOMATED by laptop_setup.ps1

The script above handles all of this. If you'd rather do it by hand:

**NIC power settings** — Device Manager → Network adapters → your **Wi-Fi
adapter** → Properties:
- **Power Management** tab: ☑ allow turn off to save power, ☑ *only* allow a
  magic packet to wake, ☑ Wake on Magic Packet
- **Advanced** tab: set *Wake on Magic Packet* / *Wake on LAN* / *PME* /
  *WoWLAN* to **Enabled**. Repeat for Ethernet if you use cable.

**Fast Startup OFF** — Control Panel → Power Options → "Choose what the power
buttons do" → "Change settings that are currently unavailable" → uncheck
"Turn on fast startup".

**MAC + IP** — `ipconfig /all` → Wi-Fi adapter → *Physical Address* (the MAC
you enter in the app) and *IPv4 Address* (the IP). Then reserve that MAC→IP
pair in your router's **DHCP Address Reservation** page (`192.168.1.1` or
`192.168.0.1`).

---

## 2. Phone app — build & install

Requires Flutter SDK (https://docs.flutter.dev/get-started/install).

```powershell
cd wakeup
flutter pub get
flutter run            # with your Android phone plugged in via USB (USB debugging on)
# or build an APK to install directly:
flutter build apk --release
# APK will be at: build\app\outputs\flutter-apk\app-release.apk
```

Copy `app-release.apk` to your phone and install it (allow "install unknown apps"
when prompted). **Tip:** install via USB cable + `adb install` — messaging apps
corrupt APKs.

### App tour — what each screen does

| Screen | What it does |
|--------|--------------|
| **Wake** | The main screen. Big ember power button sends the magic packet with one tap. Status pill shows ONLINE (green) / OFFLINE / WAKING (orange pulse) / CHECKING — it probes the laptop's IP every 15 s. Device chips appear when you add multiple laptops. The ACTIVITY panel logs every packet sent. |
| **Laptops** | Manage devices. `+` opens Add Laptop (auto-detect or manual). Each card shows name, MAC, IP:port, wake mode, and last wake time. `⋮` menu → Edit / Delete. |
| **Add Laptop** | Two ways in: **Auto-detect on network** (scans the subnet for `wol_agent.py` running on a laptop and prefills everything — see below) or manual entry. Mode picker chooses LAN / Tailscale / Relay. |
| **Guide** | The full HP + Windows 11 setup checklist, in-app, no README needed on the laptop. |

<p>
  <img src="docs/screenshots/wake.jpeg" width="220" alt="Wake screen">&nbsp;
  <img src="docs/screenshots/laptops.jpeg" width="220" alt="Laptops screen">&nbsp;
  <img src="docs/screenshots/add.jpeg" width="220" alt="Add laptop screen">&nbsp;
  <img src="docs/screenshots/guide.jpeg" width="220" alt="Guide screen">
</p>

*Left to right: **Wake** (one tap sends the magic packet, log shows what was
sent) · **Laptops** (saved devices with MAC/IP/mode) · **Add Laptop**
(auto-detect + manual) · **Guide** (BIOS/Windows steps in-app).*

#### Auto-detect (zero-typing setup)

On the laptop you want to add, run once while it's awake:

```powershell
python "C:\path\to\agent\wol_agent.py"
```

Leave that window open, then in the app: **Laptops → + → Auto-detect on
network**. The phone scans the subnet, finds the agent, and fills in
name/MAC/IP automatically — you just tap **Save Laptop**.

### Adding your laptop manually (fallback)

1. **Laptops** tab → **+**
2. Name: anything, e.g. "My HP"
3. MAC: the Wi-Fi adapter MAC (`AA:BB:CC:DD:EE:FF` — printed by
   `laptop_setup.ps1` or from `ipconfig /all`)
4. Mode:
   - **Same WiFi (LAN)** — for use at home
   - **Remote — Tailscale IP** — see Option A below
   - **Remote — Relay server** — see Option B below
5. IP: laptop's LAN IP (`192.168.1.x`) for LAN mode; the `100.x.y.z` Tailscale
   IP for Tailscale mode.
6. Tap **Save**. Go to **Wake** tab — status should show **ONLINE** when the
   laptop is on (it probes common Windows ports).

---

## 3. From Anywhere — two options

### Option A — Tailscale (try this first, 10 minutes)

1. Install **Tailscale** on the laptop and on your phone (free for personal use).
2. Log into the **same Tailscale account** on both.
3. On the laptop, find its Tailscale IP: `tailscale ip -4` in PowerShell
   (looks like `100.x.y.z`).
4. In the app, add/edit the laptop → mode **Remote — Tailscale IP** →
   IP = that `100.x.y.z`.

**Honest limitation:** Tailscale is a routed VPN — a magic packet sent to the
Tailscale IP reaches the laptop's network stack, which is **not running during
S3 sleep or shutdown**. This mode works when the laptop is in **Modern
Standby** (screen off but OS partially alive) — the packet wakes the display
session. For guaranteed wake from full shutdown/power-off, use Option B.

### Option B — Relay server (works from full shutdown) ✅ recommended

A tiny Python script runs on **any always-on device at home** (old phone,
Raspberry Pi, NAS, cheap VPS). Your phone calls it over the internet; it
broadcasts the magic packet on your home LAN.

**Setup:**

```bash
# on the always-on device (needs Python 3, no pip packages required):
cd relay
export RELAY_TOKEN="pick-a-long-random-secret"   # e.g. output of: openssl rand -hex 24
export RELAY_PORT=8787
python wol_relay.py
```

**Expose it securely** — pick ONE:

- **Tailscale (easiest):** install Tailscale on the relay device too. Phone
  reaches it at its `100.x.y.z` address. Relay URL in app:
  `http://100.x.y.z:8787` (Tailscale traffic is already encrypted).
- **Cloudflare Tunnel / ngrok:** gives you an `https://` URL — use that as the
  relay URL. Traffic is TLS-encrypted; token still required.
- **Plain port-forward:** only if you also put it behind HTTPS. Do NOT expose
  raw port 8787 to the internet — the token is the only auth.

**In the app:** laptop → mode **Remote — Relay server** →
Relay URL = `http://100.x.y.z:8787` (or your https URL), Relay token = the
`RELAY_TOKEN` you set.

**Optional hardening:** set `ALLOWED_MACS=AA:BB:CC:DD:EE:FF` so the relay
refuses to wake anything not on your list.

**Test the relay:**

```bash
curl -X POST http://<relay>:8787/wake \
  -H "Content-Type: application/json" \
  -d '{"token":"your-secret","mac":"AA:BB:CC:DD:EE:FF"}'
# -> {"ok": true, "mac": "...", "log": ["sent 102B to 255.255.255.255:9", ...]}
```

---

## 4. How to test

1. **Laptop awake:** open app → Wake tab → status should show **ONLINE**.
   (If it shows OFFLINE while the laptop is on, check the IP is right.)
2. **Sleep test:** on laptop, Start → Power → **Sleep**. In the app, tap the
   big power button. Laptop should wake in **5–15 seconds**.
3. **Shutdown test:** shut down fully (charger plugged in!), wait 30 seconds,
   tap wake. Should power on from S5.
4. **Remote test (Option B):** turn laptop off, leave the house / disable
   phone WiFi (use mobile data), tap wake → laptop powers on.
5. Watch the **log** on the Wake tab — it shows every packet sent and the
   relay response.

---

## 5. Troubleshooting — "packet sent but laptop didn't wake"

Work through this checklist in order:

| # | Check | How |
|---|-------|-----|
| 1 | Fast Startup is OFF | Power Options → "choose what power buttons do" → fast startup unchecked |
| 2 | BIOS WoWLAN enabled | F10 → Advanced → look for "Wake on Wireless LAN" / "WoWLAN" |
| 3 | Windows NIC WoL enabled | Device Manager → WiFi adapter → Power Management + Advanced tabs |
| 4 | Laptop on charger | Most laptops only do WoL-from-shutdown on AC power |
| 5 | Correct MAC | Must be the **Wi-Fi** adapter MAC, not Ethernet/Bluetooth |
| 6 | Same subnet | Phone WiFi and laptop must both be on `192.168.1.x` (not guest WiFi, not mobile data) |
| 7 | Router not filtering broadcasts | Some ISP routers (MTN/Airtel) drop `255.255.255.255`. The app also sends to `192.168.1.255` and the laptop IP — if all fail, try Ethernet WoL or Option B relay on the same LAN |
| 8 | Verify NIC sees packets | On laptop: `powercfg /waketimers` and Device Manager → adapter → Events tab after a failed attempt |
| 9 | Driver supports WoL | Some USB WiFi dongles don't support WoL at all — use the internal card or Ethernet |
| 10 | Last resort | `powercfg /devicequery wake_armed` in Command Prompt lists devices allowed to wake the PC — your adapter should appear |

**Quick sanity test without the phone:** on the laptop itself, run
`wol.exe` isn't built-in — instead test from another PC on the LAN, or just
use the app's log to confirm packets left the phone (you'll see
`Sent magic packet to ...` lines).

---

## Security notes

- The magic packet itself is harmless (it only carries a MAC address), but we
  still don't expose it raw to the internet.
- Relay mode requires a shared secret token — set a long random one.
- `ALLOWED_MACS` env var restricts which machines the relay will wake.
- No passwords are stored anywhere; tokens live in the app's local storage.

## Known limitations

- **WiFi WoL** is less reliable than Ethernet on some laptops. If wake-from-
  shutdown over WiFi is flaky, plug in Ethernet once to test — many HP laptops
  only honor WoL on the wired NIC.
- **Modern Standby (S0)** laptops behave differently from S3 — Windows may keep
  the network partially alive, in which case the machine is often pingable
  even with the screen off (the app will show ONLINE, and "wake" just turns
  the display back on).
