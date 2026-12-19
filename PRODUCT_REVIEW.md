# SUREPESA Mobile V2: product review (18 December 2026)

Review of the Wakala and Business app on `feature/business-onboarding`, done by walking through
it on a phone-size screen (connect M-Pesa, cash out TZS 50,000, record handover, reports) and
reading `lib/`. The aim: what would make it feel like a real product an agent trusts, not a demo.

## Done in this branch (`feature/v2-legit-polish`)

| Change | Why |
|---|---|
| **Kiswahili**, switchable on the first screen (SW / EN) and from the menu | Most Wakala work in Kiswahili. An English-only app tells them it wasn't built for them. Covers navigation, home, services, statuses, accounts and reports; anything not yet translated falls back to English (`lib/core/strings.dart`). |
| **One "Test mode · No real money moves" banner** on every workspace screen and the welcome screen | The test disclosure stays visible everywhere, so status labels can read as they will in production: "Completed", "Awaiting customer", "Settled", not "Sample completed" or "Refunded (sample)". |
| **Low-float alert per account**, set by the agent | The old rule flagged every account below a fixed TZS 100,000. M-Pesa float runs out faster than HaloPesa float; the agent knows their own levels. Home shows which accounts are low. |
| **Float and cash after the transaction** on the confirm screen | Before confirming a cash-out the agent sees the float they'll gain and the cash they'll hand over, and a warning if either would go negative. |
| **"Today at a glance"** at the top of Wakala Reports | Before closing, an agent needs: anything still open, accounts below their alert level, and whether the cash count matches. |

All 71 existing tests pass, plus 4 new ones (`test/agent_essentials_test.dart`).

## Recommended next (not built here)

### Trust and safety (before any real agent uses it)
1. **App lock with a SurePesa PIN or fingerprint**, and lock when the app goes to the background.
   An agent's phone sits on a counter; anyone can pick it up. (The Personal app already has this
   pattern.)
2. **Device-integrity block in release builds**: refuse to run with Developer options or USB
   debugging on, plus a Play Integrity check on the server. Built for the Personal app on
   `feature/native-app-devmode-block`, it can be moved over.
3. **Show who did what.** Each record should carry which team member made it, once outlet team
   logins exist.

### Daily work at the counter
4. **Search Activity by reference, phone number or amount.** Disputes start with "I sent you
   money an hour ago".
5. **Quick amounts** (10,000 / 20,000 / 50,000) and recent customers on the amount step.
6. **Show the commission earned** on the confirm screen and the receipt, not only in Reports.
7. **Share the receipt** to WhatsApp or SMS from the receipt screen (preview text exists already).
8. **Close the day**: one action that records the cash count, locks the day, and produces a
   summary an owner can see.

### Business side
9. **Show the payer's name on a confirmed collection** where the provider returns it. Staff
   checking payments by SMS today rely on the name.
10. **Daily settlement statement per provider** (expected, received, difference), downloadable.

### Polish
11. On the web preview, the first screen took several seconds to appear (dark splash, then the
    welcome). Keep the intro to a second or two, or show it only on first launch.
12. Many screens still contain "sample" in body text and dialogs. With the banner in place, the
    rest can be reworded the same way.
13. Translate the remaining screens (provider connection wizard, applications, outlets, recovery)
    and have a native Kiswahili speaker review the wording.

## Not a UI problem

The app is ready to demonstrate. It isn't ready for real money until a provider or aggregator
gives real access: see `INTEGRATION_READINESS.md`. That remains the critical path.
