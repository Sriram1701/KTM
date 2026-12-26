# Release Keystore Backup Guide — READY TO NAVIGATE

**Project:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`  
**Android Application ID:** `com.readytonavigate.app`  
**Keystore Location:** `C:\Users\lovel\Keystores\ready-to-navigate-upload-keystore.jks`  
**Keystore Alias:** `ready-to-navigate-upload`  
**Validity:** 25 years (until Saturday, 9 December 2051)

---

## 1. Why Backup Is Critical

- **Loss of the upload keystore means you cannot publish app updates** on Google Play Store unless you have Google Play App Signing enabled and go through Google Play Console's key reset process (which requires identity verification and delays).
- **Never** lose either the `.jks` file or its passwords (`storePassword` and `keyPassword`).

---

## 2. Verified Certificate Metadata

| Field | Value |
|-------|-------|
| **Alias** | `ready-to-navigate-upload` |
| **Algorithm / Key Size** | RSA 2048-bit |
| **Valid Until** | Saturday, 9 December 2051 |
| **SHA-1** | `F8:6F:24:42:0E:92:A0:84:33:65:93:84:B6:2B:EA:60:59:42:BA:98` |
| **SHA-256** | `D7:18:E4:30:A6:26:F3:25:82:2F:D2:89:B3:77:49:67:17:AC:5A:57:3C:A3:92:F2:DE:D2:52:68:A8:FA:D5:FA` |

---

## 3. Recommended Backup Strategy

1. **Offline Encrypted Backup:**
   - Copy `C:\Users\lovel\Keystores\ready-to-navigate-upload-keystore.jks` to an encrypted USB drive or external SSD stored in a secure physical location.
2. **Password Manager:**
   - Store the `storePassword`, `keyPassword`, and `keyAlias` in a reputable password manager (e.g., Bitwarden, 1Password, KeePassXC).
3. **Never Commit or Upload Publicly:**
   - Do **not** commit `.jks`, `.keystore`, or `key.properties` to Git, GitHub, or any cloud drive without strong client-side encryption.
   - Do **not** copy the keystore into `website/`, `assets/`, or `build/`.
4. **Google Play App Signing:**
   - When enrolling in Google Play App Signing during first Play Console upload, Google manages the final **App Signing Key**, while your `.jks` acts as the **Upload Key**.
   - Keep both your local upload keystore backup and Play Console recovery access safe.

---

## 4. Verification Before Archiving

Before storing a backup copy, verify it can be listed (without exposing passwords):

```powershell
& "C:\Program Files\Eclipse Adoptium\jdk-21.0.13.10002-hotspot\bin\keytool.exe" -list -v -keystore "C:\Users\lovel\Keystores\ready-to-navigate-upload-keystore.jks" -alias "ready-to-navigate-upload"
```

Confirm the SHA-1 and SHA-256 fingerprints match the table above.
