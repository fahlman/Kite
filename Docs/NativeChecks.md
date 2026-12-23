# Native checks

Read this before you open a built copy of Kite on a Mac, or rebuild a changed
helper. [The project profile](../REPO_AGENTS.md#checks) says which changes need a
native check, and how to book one.

## Checking the app and helper

Inspect the signed running app and use its Settings. Record each actual scenario
in [VALIDATION.md](VALIDATION.md) and issue #1.

Launching any copy of Kite can change the helper registration that all copies
share ([why](../PLAN.md#registration-and-lifecycle)).

## Rebuilding a changed helper

- Under the same build number, first turn background updates off in Settings and
  save, so Service Management unregisters the old embedded service. Turn it on
  again after launching the new build.
- With a new build number, the launch registers the new helper itself.
- Release upgrade and relocation behavior is not yet accepted.

## The first native check on a Mac that ran Aerostat

Before the first native check of `Kite.app` on a Mac that has run
`Aerostat.app`, make sure nothing of Aerostat's is still registered. The two
share their identifiers, so a registration Aerostat left could answer in Kite's
place. Delete no copy of Aerostat: that needs Ryan's explicit OK for that copy.

1. If Aerostat is still there, open its Settings ▸ Updates. Turn off **Open at
   Login**, which applies at once. Turn off **Keep updating when Aerostat is
   closed** and click **Save Changes**; only the save unregisters the helper.
2. Go on once that tab says "Updates run while Aerostat is open." Then quit
   Aerostat.
3. Whether or not Aerostat was there, run
   `launchctl print gui/$UID/com.fahlsing.DDNS.Helper`. It must answer "Could
   not find service". System Settings ▸ General ▸ Login Items must show no
   Aerostat either.
4. If step 2 or 3 shows anything else, the native check isn't clean. Leave
   everything in place, record what you saw in issue #1 and ask Ryan.
