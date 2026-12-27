# Octave-Full-Wasm

[English](README.md) · [中文](README.zh.md) · [Deutsch](README.de.md)

GNU Octave 11.3.0, in WebAssembly verpackt, damit es komplett auf deinem eigenen Rechner
laeuft — im Browser, unter WASI oder hinter einer schlanken C-ABI. Kein Server fuehrt
jemals deinen Code aus. Wenn eine Eigenwertrechnung deinen Laptop-Luefter abheben
laesst, bleibt das streng zwischen dir und deinem Browser-Tab.

Nachdem **Einfacht** drei Monate lang jede einzelne Zahl geprueft hat, die wir uns in
Prosa zu schreiben trauten, haben wir aufgehoert zu kaempfen. Diese README ist kein
Datenblatt und hortet keine Benchmarks, Dateizaehler oder stolzen Tagebuecher. Nimm sie
als Einladung: Komm rein, probier es aus und hol dir die echten Fakten direkt aus den
Traegern, die tatsaechlich ehrlich bleiben.

## Was steckt drin

Derselbe Interpreter in fuenf Varianten, jede mit genau einem Namen:

| Linie | Wo sie laeuft | Voraussetzung | Laune |
|---|---|---|---|
| `wasm32` | Jeder moderne Browser | Keine COI-Header, ein Thread | Ruhig, hoeflich, laeuft fast ueberall |
| `wasm64` | Moderne Browser mit `memory64` | COI-Header + Threads (`mimalloc`) | Mag mehr RAM und meckert laut, wenn etwas fehlt |
| `wasi32` | `wasmtime` / `node:wasi` | Standard-WASI Preview 1 | Kopflos, keine Grafik, null Geduld fuer `.oct` |
| `cabi` | Nativer Host (`liboctave_embed`) | Ein C-Linker | Am naechsten am Desktop-Octave |
| `nshm` | Rust-Hosts | `nsh-core` | Gleiche Engine, weniger Segfault-Ausreden |

Kein stilles Ausweichen zwischen Linien. Wenn ein Host nicht liefern kann, was verlangt
wird, sagt er es laut, statt so zu tun, als haette es geklappt.

## Mal ausprobieren

Das fluechtige Web-Verzeichnis zusammenbauen und lokal ausliefern:

```sh
bash build/assemble-site.sh _site
python3 build/serve-coi.py --dir _site --port 8080          # wasm64 (mit COI)
python3 build/serve-coi.py --dir _site --port 8081 --no-coi # wasm32 (ohne COI)
```

Ein einfaches `python3 -m http.server` sendet weder COI-Header noch `ETag` + `no-cache`
— dann laedst du bei jedem Neuladen den ganzen Interpreter nochmal herunter. Fuer
`wasi32`, `cabi` und `nshm` schau einfach direkt in [`wasi32/`](wasi32/),
[`cabi/`](cabi/) und [`nshm/`](nshm/).

## Pakete (diesmal wirklich)

Wir haben unseren selbstgebauten Paketmarkt, die Schattendatenbank und die
Compiler-Experimente im Browser eingemottet. Paketverwaltung ist jetzt schlicht das
originale GNU Octave `pkg`:

- Reine `.m`-Archive von Octave Forge lassen sich direkt ueber natives `pkg` installieren.
- C++-Pakete fuer `wasm32` und `wasm64` kommen als vorgebaute `<pkg>-<ver>-<arch>-api-v61.tar.gz`-Archive (per `dylink.0` geprueft, falsche Architektur fliegt an der Tuer raus).
- Statisches `wasi32` hat kein `dlopen` und lehnt `.oct`, `.mex` und `src/` hoeflich, aber laut ab.

Grenzen bleiben Grenzen: keine Subprozesse, keine Shell, kein JVM/Qt/PortAudio/Magick.
Lieber offen hinschreiben als hinter einem Ladekreisel verstecken.

## Wo die echten Fakten wohnen

Verlass dich nicht auf Erinnerungen (auch nicht auf diese Seite), sondern lies die
Einfacht-Traeger und Repo-Register direkt:

| Datei | Warum man sie oeffnet |
|---|---|
| [`STATE.md`](STATE.md) | Maschinell gerenderter Live-Status aus dem Ledger |
| [`FACTS.json`](FACTS.json) | Messwerte, jeweils mit eigenem Nachfahrbefehl |
| [`PRINCIPLES.md`](PRINCIPLES.md) | Ausfuehrbare Regeln, die das Repo nicht verbiegt |
| [`AGENTS.md`](AGENTS.md) | Betriebsvertrag, falls du (oder ein Agent) hier aenderst |
| [`questions/`](questions/) | Offene Tickets und nicht beendete Diskussionen |
| [`history/`](history/) | Append-only-Archiv, wie wir hierher kamen |
| [`build/official-tests/four-line-comparison.json`](build/official-tests/four-line-comparison.json) | Aktueller Vergleich der offiziellen Octave-Testsuite |
| [`DEPLOY.md`](DEPLOY.md) · [`docs/embed-api.md`](docs/embed-api.md) | Hinweise zu Hosting und Einbettung |

<!-- AUTO:FILES -->
```
group                           files        bytes
assets/                            83     120.6 MB
release/                           13      76.8 MB
history/                          147       2.1 MB
build/                            367       1.9 MB
test/                             162     981.2 KB
zreflect/                          26     807.7 KB
upstream-patches/                  20     435.1 KB
bridge/                            18     227.6 KB
(root)                             14     193.9 KB
vendor/                            21     123.5 KB
reflect-local/                      3      96.7 KB
wasi32/                             8      64.2 KB
.githooks/                          6      55.9 KB
questions/                         16      41.1 KB
docs/                               6      31.6 KB
.github/                            3      19.3 KB
nshm/                               4       9.4 KB
embed/                              2       5.1 KB
upstream/                          18       4.1 KB
cabi/                               4       3.4 KB
.zcode/                             1        252 B
(total)                           942     204.4 MB
```

Dateiliste: `git ls-files` — dieser Block ist eine Zusammenfassung, damit das README lesbar bleibt.
Erneut ausfuehren: `python3 .githooks/update-readme.py --check`
<!-- /AUTO -->

## Lizenz

AGPL-3.0-or-later fuer Build-Glue, Browser-Host und Fork-Aenderungen. GNU Octave selbst
steht unter GPL-3.0-or-later; mitgelieferte Numerik-Bibliotheken behalten ihre eigenen
Lizenzen. Da einzelne Bausteine GPL-2.0-only sind, wird das Gesamtpaket unter
AGPL-3.0-or-later verteilt. Die komplette Liste steht in
[`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md); dieses Repository ist der
zugehoerige Quellcode nach AGPL-3.0 §13.
