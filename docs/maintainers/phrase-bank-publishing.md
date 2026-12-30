# Publishing the phrase bank

How a change of the bank's lines reaches the app, step by step. [ADR 0048](../architecture/adr/0048-update-the-phrase-bank-from-our-own-site.md) holds the rules (section 8 for the steps, section 3 for the keys); this page holds the commands, in order. `phrase-bank` (`Tools/PhraseBankTool`) does every step that needs no private key: it reads none and signs nothing. The manifests are signed on the phone, and the root messages offline, with the [recovery key](phrase-bank-recovery-key.md).

## Where things are

In the data repository:

| Path | Contents |
|---|---|
| `bank/<market>.<part>.json` | The lines, as text a person reads and compares: the only files edited by hand |
| `publication/approved.json` | The approved list, newest first in each market and part |
| `publication/files/<sha256>.json` | The built files; one that leaves the list stays here |
| `publication/r<generation>/root/<epoch>.json` | The signed root messages |
| `publication/r<generation>/manifests/<epoch>.<version>.json` | The signed manifests |

## Set up

```sh
swift build -c release --package-path Tools/PhraseBankTool
PB="$PWD/Tools/PhraseBankTool/.build/release/phrase-bank"
DATA=<the clone of the data repository>
OUT=<a new folder outside both repositories>
KEYS=(--generation 1 --recovery-key <recovery.pub>)
```

`recovery.pub` is the 65 bytes of the public key that the app pins. Take it from there or from the drive of the offline machine, never from the data repository, whose files it checks. Before the first root message is signed, `build` and `report` run with `KEYS=(--generation 1)`.

`build`, `report`, `check`, `site` and the commands of a root message compare the clone with the branch that holds the merged commits, `refs/remotes/origin/main` unless `--branch` gives the full name of another. Run `git -C "$DATA" fetch origin` before each of them: nothing that the branch has signed or built may be missing or changed in the clone.

Every command ends with 0 when it did its step, 1 when it refused or found something wrong, with the reason on standard error, and 2 when the line is no use of it.

## A publication

1. **The content pull request,** in the data repository. Edit the texts under `bank/`, then:

   ```sh
   "$PB" build "${KEYS[@]}" --data "$DATA"
   "$PB" report "${KEYS[@]}" --data "$DATA" --out "$OUT/report.md" --panels <the panels' results>
   "$PB" check "${KEYS[@]}" --data "$DATA"
   ```

   `build` adds each new file to the list above the older revisions. An older one leaves the list only with `--drop <sha256>`: keep the revision before the newest, and every one that an app version in use bundles or needs; drop them all when the newer file corrects wrong content or a `minimumBuild` too low. To withdraw the newest file, first put its text back, which works only while the last signed manifest still lists the file of that text. A file that was signed and then left out never comes back, whether a newer one took its place or the newest was withdrawn: `build`, `report`, `check` and `rebuild` refuse it, and so does the phone, by the same rule. To bring withdrawn content back, change the text, if only by one word: that makes a new file, which `build` gives a revision above every one signed. The same bytes come back only with a new key, which has signed nothing. The report describes every listed file that the last signed manifest has not, each against the one before it, and running it again writes it again. Each file takes the next revision after the highest one merged or signed for its market and part: `build`, `report` and `check` refuse a list edited by hand that skips one. Commit the files that `build` wrote, and give the report in the pull request. The owner's yes on the report is the merge.

2. **The rebuild,** from the merged commit:

   ```sh
   git -C "$DATA" fetch origin
   "$PB" rebuild "${KEYS[@]}" --data "$DATA" --commit <the merged commit, 40 digits> --out "$OUT"
   ```

   It writes `<epoch>.<version>.payload.json` and `<epoch>.<version>.signing.json`, and prints the fingerprint. Post the fingerprint on the pull request; the signing file goes to the phone by AirDrop. A second run elsewhere gives the same bytes.

3. **The signature,** on the phone. The owner compares the numbers with the report's, and with them what each changed trade was and is, what each added or removed one holds (a trade with a new id is one of each) and the order of the trades, then the fingerprint with the pull request's, and signs. The 64 bytes of the signature come back by AirDrop.

4. **The signature pull request,** on a branch from the data repository's `main`:

   ```sh
   "$PB" envelope "${KEYS[@]}" --data "$DATA" --payload "$OUT/<epoch>.<version>.payload.json" --signature <the signature>
   "$PB" check "${KEYS[@]}" --data "$DATA"
   ```

   Commit the manifest that `envelope` wrote, and merge it before any other build, a withdrawal too: a rebuild from a `main` without it gives its version a second time, which the phone refuses because it has signed that version already. `check` rebuilds the last signed manifest from its source, and is the check of this pull request too. It also refuses a link, a name that is not UTF-8 or a file that the tool would not write under `publication/files` and `publication/r<n>`, and passes a pull request that takes one away; and a new message of another generation than the one given, so the first messages of a new recovery key are checked with its own `--generation` and `--recovery-key`.

5. **The site,** after that merge:

   ```sh
   "$PB" site "${KEYS[@]}" --data "$DATA" --out "$OUT/site"
   "$PB" monitor "${KEYS[@]}" --folder "$OUT/site"
   ```

   Copy `$OUT/site/bank` to the site in this order: the new files, the root messages, then `manifest.json`; only after it, remove the files that the folder no longer has. Then read what the site serves:

   ```sh
   "$PB" monitor "${KEYS[@]}" --folder "$OUT/site" --site https://<the bank's host>
   ```

   The bank's host is not chosen yet: it must be a name of the project's domain that reaches the data repository's pages straight, with no content network in between (section 1).

## A new signing key

The phone makes the key and gives its public half, 65 bytes, as a file.

```sh
"$PB" root-key "${KEYS[@]}" --data "$DATA" --public-key <the phone's public key> --out "$OUT/root-key.json"
```

The fingerprint it prints must be the one on the phone's screen. Sign `root-key.json` as the [recovery key's page](phrase-bank-recovery-key.md#sign-a-root-message) says, and bring the signature back as `root-key.sig`:

```sh
"$PB" root-envelope "${KEYS[@]}" --data "$DATA" --payload "$OUT/root-key.json" --signature <root-key.sig>
```

Commit the message it wrote and merge it. Then rebuild, sign and publish a manifest from the commit that has the message, steps 2 to 5 above, with every file in the signing file. The key and its manifest go to the site together: `site` refuses a key that has signed none.

## A stop

When the signing key is lost or may be in other hands:

```sh
"$PB" root-stop "${KEYS[@]}" --data "$DATA" --out "$OUT/root-stop.json"
```

Sign `root-stop.json` with the recovery key, as for a key, and bring the signature back as `root-stop.sig`:

```sh
"$PB" root-envelope "${KEYS[@]}" --data "$DATA" --payload "$OUT/root-stop.json" --signature <root-stop.sig>
"$PB" check "${KEYS[@]}" --data "$DATA"
```

Commit the message it wrote and merge it: a stop that only the site has would be lost at the next publication. Then, from the merged `main`:

```sh
"$PB" site "${KEYS[@]}" --data "$DATA" --out "$OUT/stopped"
```

Under a stop a device uses only the bundled files that the message names: every file of the approved list, or those given with `--keep <sha256>…`. The site then serves the root messages with no manifest and no file, until a new key. Run the monitor as in step 5.
