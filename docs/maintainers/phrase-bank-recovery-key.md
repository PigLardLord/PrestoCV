# The phrase bank's recovery key

The recovery key signs the root messages of the phrase bank's updates: a change of signing key (`key`) or a stop (`stop`). [ADR 0048](../architecture/adr/0048-update-the-phrase-bank-from-our-own-site.md) holds the rules (section 3 for what the messages do, section 8 for how they are made); this page holds the commands. The private key exists only on paper and, while a message is being signed, in the memory of an offline machine.

## What it needs

- OpenSSL 3 on a live image of a major Linux distribution, checked against the distribution's signed checksums in the clean account, the macOS account that agents never use. `openssl version` must say 3: OpenSSL 1.1 can print the private key with a 33rd byte, a leading `00`.
- The machine started from that image with no network, working in a folder held in memory (`/tmp` on a live system).
- A removable drive, which brings payloads in and takes signatures and public keys out, never the private key.

## Make the key

```sh
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out k.pem
openssl ec -in k.pem -text -noout
openssl pkey -in k.pem -pubout -outform DER | tail -c 65 > recovery.pub
openssl dgst -sha256 recovery.pub
```

On paper, in two places: the 32 bytes after `priv:` (64 hexadecimal digits) and the public key's fingerprint, the 64 digits the last command prints. `recovery.pub` leaves on the drive, for the release that pins it.

## Rebuild it from paper

Write `k.cnf`, one line each, with the 64 digits from the paper in place of the placeholder:

```text
asn1=SEQUENCE:k
[k]
v=INTEGER:1
p=FORMAT:HEX,OCTETSTRING:<64 hex digits>
c=EXPLICIT:0,OID:prime256v1
```

```sh
openssl asn1parse -genconf k.cnf -out k.der
openssl ec -inform DER -in k.der -out k.pem
openssl pkey -in k.pem -pubout -outform DER | tail -c 65 | openssl dgst -sha256
```

Go on only when the fingerprint the last command prints equals the one on paper and the one the app pins.

## Sign a root message

The bank's tool writes the payload with no line feed at its end: `phrase-bank root-key` makes a `key`, `root-key.json`, and `phrase-bank root-stop` a `stop`, `root-stop.json` ([Publishing the phrase bank](phrase-bank-publishing.md#a-new-signing-key)). It comes in on the drive as `root.json`.

```sh
cat root.json
grep -o '"publicKey":"[^"]*"' root.json | cut -d'"' -f4 | base64 -d | openssl dgst -sha256
{ printf 'PrestoCV phrase bank root v1\n'; cat root.json; } > m
openssl dgst -sha256 -sign k.pem -out root.sig m
```

Read the payload first: its action, its epoch and, for a `stop`, its hashes, those of `approved.json`: a device under the `stop` uses only the bundled files they name. For a `key`, the second command prints the fingerprint of the key the payload names: sign only when all 64 digits equal those on the signing app's screen. `root.sig` leaves on the drive, and the machine is shut down. OpenSSL writes the signature in DER: `phrase-bank root-envelope` converts it to raw (r, s), refusing a DER that is not strict, verifies it with the pinned recovery key and writes the envelope in the data repository, for a pull request.
