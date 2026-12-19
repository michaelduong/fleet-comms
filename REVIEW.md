# Review guide

## What this repo is

Fleet Comms is a macOS voice interface to a local Firstmate fleet, with an optional iPhone handset.
The Mac handles speech and replies; the phone pairs with it and can play replies and show a Live Activity.

## What failure looks like (ranked)

1. **Private data or pairing authority escapes.** Trace changes to voice, transcripts, logs and the phone link through `Sources/NotchVoice/App/`, `Sources/NotchVoice/Realtime/`, `Sources/NotchVoice/Settings/PhonePairings.swift` and `Sources/Shared/Phone*`. Check the privacy claims in `README.md` and `docs/guide.md` against the actual paths.
2. **A reply is lost or played twice.** Trace phone disconnect, wake failure and takeover in `Sources/NotchVoice/Phone/PhoneSpeechPlayer.swift`, `Sources/NotchVoice/App/AppModel+Phone.swift`, `Sources/NotchVoice/Voice/ReplySpeaker.swift` and `Sources/Phone/PhoneModel+Speech.swift`. A late reset must not skip unheard speech; cancellation must not resurrect an old reply.
3. **The phone cannot pair or reconnect.** Inspect listener cancellation and replacement in `Sources/NotchVoice/Phone/PhoneServer.swift`, address selection in `Sources/NotchVoice/Phone/PhoneAddress.swift`, and connection handling in `Sources/Phone/PhoneModel*.swift`. Check changed behavior against `Tests/NotchVoiceTests/PhoneSocketTests.swift`, including overlapping restarts and failed listeners.
4. **The reply disappears from the lock screen.** Follow ordered updates, queue exhaustion, background activity lifetime and the final sentence in `Sources/Phone/LiveActivityController.swift`, `Sources/Phone/PhoneModel+Speech.swift`, `Sources/PhoneLive/` and `Sources/Shared/LiveCard.swift`. iOS can end an activity after eight hours or a swipe; reopening the app is the documented recovery.
5. **A clean build or release cannot be used.** Review dependency resolution in `Vendor/OnnxRuntime/Package.swift`, local versus release signing in `Config/Signing.xcconfig` and `project.yml`, and release behavior in `scripts/release.sh`. Cold builds previously lost the runtime archive, and hardened runtime previously prevented ad-hoc builds from launching.

## Always check

- Trace touched behavior through both the Mac and handset where they share a protocol, including failure, teardown and retry. Check `Sources/Shared/` and the relevant tests, not just one side.
- For pairing changes, check one-time code expiry, address fallback, per-phone revocation and listener replacement. Documentation must tell readers to install the phone app before displaying its short-lived code.
- For speech and Live Activity changes, follow the entire reply through idle, an interruption, a dry audio queue and the last sentence. Check background restrictions and distinguish ActivityKit state proof from visual proof.
- For user-facing instructions or release notes, compare `README.md`, `docs/guide.md`, `CHANGELOG.md` and the actual controls. Release notes also appear outside the repository, where relative links may not work.
- A new developer switch goes in the Developer switches table in CONTRIBUTING.md, and a new docs image goes in docs/images/README.md.
- Keep test data, screenshots and logs free of real pairing codes, keys, transcript content and personal identifiers. Test fixtures should be isolated from normal settings and real services.
- Check the source project specifications when changing generated Xcode projects, and verify the generated projects match. For a bug fix, check the regression test exercises the real failure rather than a constant or a substitute condition.

## Skip

- Generated build output and generated files, including generated Xcode project diffs when the corresponding source specification is being reviewed; still check that generated projects match their specifications.
- Lockfiles, vendored or third-party code and asset contents, except when the change itself affects a dependency, license, asset or generated output in a way the tools do not verify.
- Formatting, lint findings and other diagnostics already reported by the applicable lint or CI checks. Do not assume a check ran or covered a path without evidence.

## Check script

Run `scripts/check` from the repository root. It runs the ordinary macOS unit tests named in `CONTRIBUTING.md` through `xcsift`, reusing the ignored `build/` directory. The five-minute target is for a warm build; a first run must also resolve and build dependencies. It does not run the opt-in hardware, network or handset simulator proofs. Run the other checks required by `CONTRIBUTING.md` separately.

## Review conduct and findings

Investigate with read-only tools. Apply these checks to the diff and its callers; the description and earlier comments are context, not evidence.

- Report a bug only with a reachable trigger, a concrete consequence and `path:line` evidence. Verify relevant guards and intentional tradeoffs first.
- Rank findings by impact. Use one bullet per root cause, at most 60 words, with the smallest useful fix. If the bug is part of a pattern, say so and identify the other cases that need the same fix.
- Exclude style preferences, hypothetical risks, generic advice and diagnostics already reported by a check. Report at most three concrete nit findings.
- On re-review, update existing findings instead of repeating fixed or rebutted issues unless new evidence changes the conclusion. State material verification limits honestly.
- When clean, return exactly: "No actionable findings in this PR."
