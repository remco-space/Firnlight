# Firnlight — Product Brief

Firnlight curates desktop wallpapers from the user's own Photos library: it
finds high-resolution nature photos without people, learns the user's personal
taste from quick pairwise comparisons, and maintains a Photos album that System
Settings can rotate as wallpaper.

It runs on macOS 27+ and, on iPhone and iPad, iOS 27+, and follows the
current system design language. The Mac is where wallpaper happens: only
there does the album become the desktop. On iPhone and iPad Firnlight is a
companion — the same finding, learning and curating, feeding the same album —
but it never sets wallpaper.
Requirements apply everywhere unless marked *(macOS)* or *(iPhone and iPad)*.

This document is the product brief: WHAT the user experiences and WHY, in
human-readable language. Product and UX design must always be verifiable
against it. It deliberately contains no APIs, algorithms, or thresholds — the
technical documentation is the code itself (see CLAUDE.md for the contract).

The app has three tabs matching the three stages of the journey:
**Library** (find & rank) → **Duel** (learn taste) → **Export** (the album).

---

## 1. Photos access & privacy

- **FR-1.1** The app asks for Photos access only when the user takes an
  explicit action, never silently at launch.
- **FR-1.2** The Library tab reflects the current access state (not yet asked /
  granted / limited / denied / restricted) and offers the right next step for
  each: a grant button, or a shortcut into Privacy Settings. A limited
  selection counts as not yet granted (FR-1.8).
- **FR-1.3** A grant made in System Settings while the app is open takes
  effect when the user returns to the app — no relaunch needed.
- **FR-1.4** The app only ever adds or removes photos in its own wallpaper
  album; it never edits or deletes the user's actual photos. *(Why: trust — the
  library is safe.)*
- **FR-1.5** Everything happens on the user's own devices, and photo content
  never leaves them for third-party servers. There are two exceptions, both
  Apple's and both the user's own: their iCloud account, which carries their
  judgments — never photos — between their devices; and Private Cloud Compute,
  for work the device cannot do alone. One further exception is Apple's alone:
  its maps service may be told where a photo was taken — never anything else
  about it — to learn what that place is called (FR-5.13).
- **FR-1.6** *(macOS)* Launching the app twice just brings the already-running
  window forward instead of opening a second one. *(Why: two copies running at
  once could destroy the taste the user has trained.)*
- **FR-1.7** *(macOS)* Firnlight is a single-window app: closing the window
  quits it, as does ⌘Q (FR-8.3). *(Why: for a single-window utility a
  windowless, still-running state is a no-op with nothing for the user to do.)*
  If a sync is running, quitting waits for it to finish or undo itself (FR-6.8).
- **FR-1.8** Firnlight works only with access to the whole library. Given a
  limited selection it does nothing but say so and offer the upgrade to full
  access — including when access is narrowed while the app is open — rather
  than appearing to work on part of a library.
- **FR-1.9** Firnlight asks before every change it makes in Photos, naming
  exactly what will be created, added, or removed. The user can turn off asking
  for each kind of change from the alert itself, and turn it back on in the
  app's settings. *(Why: the library is the user's, not the app's — but a
  warning that can never be dismissed for good is one nobody reads.)*

## 2. Finding candidate photos (Library tab)

- **FR-2.1** The app looks for photos that could plausibly work as wallpaper:
  wide (landscape) orientation and high enough resolution for a modern display.
  Older, smaller photos are not thrown out — they are admitted and simply
  ranked lower if the user's choices show they matter. *(Why: photos from older
  cameras are rarer and shouldn't be thrown away outright.)*
- **FR-2.2** Keeping up to date only ever adds genuinely new photos, never
  duplicates, and refreshes what can change in Photos — in particular the
  favorite heart.
- **FR-2.4** Catching up shows live progress and what changed (new /
  re-queued / removed). A change small enough to be instant simply appears.
- **FR-2.5** If the user edits a photo (crop, adjustments) after it was
  examined, only that photo is re-examined — never the whole library.
- **FR-2.6** Photos deleted from the library, or edited until they no longer
  qualify (e.g. cropped too small), drop out of the app automatically —
  including while the app is open, without a re-scan. A photo drops out only
  on the library's word that it is gone or no longer qualifies — never
  because the library could not be read, or was read only in part. Where
  the app cannot tell which, it keeps what it has, says so (FR-8.12), and
  looks again; a library that really did shrink is reflected as soon as the
  app can tell. *(Why: the app's examination of a library is hours of work;
  a moment's bad read must not cost it, and a real deletion must not
  linger.)*
- **FR-2.7** Firnlight is always current with the user's library: it catches
  up at launch and follows changes as they happen, with nothing to press.
  There is no re-scan control, because there is nothing a re-scan would find
  that the app has not already found.

## 3. Analysis (Library tab)

- **FR-3.1** The app examines each candidate on-device and keeps only what
  could actually hang on a desktop: nature or cityscape scenes, with no person
  prominent enough to be the subject and no crowd, and free of the flaws that
  rule a photo out however good the scene — a finger over the lens, a badly
  blurred or smeared frame. Screenshots and other utility images are set aside
  too. Admission is not judgment: a trait the app measures in order to keep or
  set aside a photo is still measured for what follows, so the user's own
  choices can weigh it among the photos that were kept (FR-5.2). The bar for
  keeping is, as the app ships, set generously for that reason — it rules out
  only what could not hang on a desktop at all, and leaves where the user's
  own line falls to the user, who may also move the bar itself (FR-11.1).
- **FR-3.2** After analysis, the user sees how many photos were set aside and
  why, each reason named in the user's own terms.
- **FR-3.3** Analysis can be interrupted at any time.
- **FR-3.4** Photos stored only in iCloud are deferred, not skipped: the app
  finishes everything local first, then comes back to download and examine the
  rest. Progress honestly distinguishes "waiting on iCloud" from "done" — the
  app never claims completion while deferred work remains. Deferred photos
  are retried by the app itself when network and power allow, never by the
  user pressing retry.
- **FR-3.5** The Library tab says what the pipeline is doing and what remains,
  and offers only stopping it — and resuming, if the user stopped it. Work the
  app should be doing anyway is never gated behind a button the user has to
  find.
- **FR-3.6** A long run needs no babysitting: it keeps going unattended, on
  power, for as long as the system allows it to — and where the platform would
  suspend it in a way the app cannot prevent, that limit is disclosed rather
  than presented as still working (FR-8.12). The user can stop it at any
  moment. If continuing would cost too much battery or run the device hot, it
  pauses and says it is waiting.
- **FR-3.7** The app obeys the user's system-wide choices about which networks
  may carry data, rather than inventing a rule of its own. When photos must come
  down from iCloud and the network does not allow it, the app says what it is
  waiting for.
- **FR-3.8** A photo that records less than others — where or when it was
  taken, or anything the app could not determine from it — is never set aside
  for the gap: it is ranked on what is known, and counts as the user's own
  choices imply (FR-5.2). A device that cannot examine photos as deeply still
  finds, learns and curates; it simply knows less. *(Why: a library spans
  decades, cameras and devices, and the photos carrying the least about
  themselves are often the best ones.)*

## 4. The ranked grid (Library tab)

- **FR-4.1** Accepted photos appear as a thumbnail grid, best first, scrolling
  smoothly even with many hundreds of items.
- **FR-4.2** Near-duplicate shots of the same scene are collapsed so the grid
  isn't cluttered with the same view repeated. *(Why: re-takes of one vista
  should compete as one wallpaper, not crowd out variety.)*
- **FR-4.3** When duplicates are collapsed, the app keeps the best of the
  bunch by the same standards it ranks by.
- **FR-4.4** Favorites show a heart badge, and every thumbnail shows its
  current score.
- **FR-4.5** The grid re-orders itself live as the app learns the user's taste
  from duels. Live means whenever the grid is on screen: while the user is busy
  elsewhere — mid-duel especially — the ranking need not be kept current in the
  background, only brought up to date by the time they see it again. This holds
  for content as well as order, and for all three Library views (FR-4.9):
  whatever changes — a scan finding or refreshing photos, analysis finishing, a
  verdict or ignore given anywhere — the visible view brings itself up to date,
  and the user is never given, and never needs, a manual refresh control. *(Why:
  recomputing an order nobody is looking at is wasted work on a busy device,
  and a refresh button admits the app cannot tell when its own data changed —
  it always can.)*
- **FR-4.6** Every photo, anywhere in the app (grid, export preview, duel),
  offers three actions: "Open in Photos", "Not Wallpaper Material", and "Ignore
  This Photo" — reached by right-click on the Mac and by touch on iPhone and
  iPad, and always also by name as a command (FR-8.3, FR-8.4), never only by a
  gesture. The two verdicts are toggles: choosing one again on a photo that
  already carries it reverses it — undoing a decision uses the same action as
  making it. All three apply only to the exact photo, never to its collapsed
  near-duplicate siblings (FR-4.2).
- **FR-4.7** "Not Wallpaper Material" records the same absolute bad-quality
  verdict as "Both Are Bad" (FR-5.7): a judgment of the photo's visible,
  weighable merits. It does **not** remove the photo — it stays in the grid,
  future duels, and the album-size suggestion, but sinks in the ranking over
  time and so out of the album, subject only to FR-5.2's equal-terms window.
  Clearing the verdict (FR-4.6) returns the photo
  to normal standing, as if it had never been marked. Using it mid-duel
  advances to a fresh pair. *(Why: this verdict teaches the app what bad looks
  like, so it must be given for reasons visible in the photo — a flaw the app
  cannot see belongs to "Ignore This Photo" (FR-4.8).)*
- **FR-4.8** "Ignore This Photo" fully removes a photo from the grid, future
  duels, the album-size suggestion, and (on next sync) the album. It is the
  right verdict when the flaw is one the app cannot see — orthogonal or
  emotional, e.g. a person the user would rather not face every day — even on
  a genuinely good shot. *(Why: marking such a photo poor quality instead
  would teach the app a falsehood about photos like it; ignoring removes it
  without teaching anything.)* While a photo is ignored its quality verdict
  cannot be changed: the control stays visible but is unavailable, and says
  why. Un-ignoring re-enables it, with any earlier verdict still in force.
  Using it mid-duel advances to a fresh pair.
- **FR-4.9** The Library tab switches among three views: Library (top
  candidates), Not Wallpaper Material, and Ignored. The latter two list the
  photos currently carrying that verdict — however it was given, from the grid
  or in a duel — and the same toggle (FR-4.6) clears it from there, returning
  the photo to the normal grid, duels, and album sizing.
- **FR-4.10** Every thumbnail is a clean, fixed-shape tile with the photo
  filling it; clicks and taps land only on the visible tile — a wide
  panorama must not spill over or steal clicks from neighboring cells.
- **FR-4.11** Switching tabs is instant: a tab still loading shows progress
  instead of holding up the rest of the app — especially Export.
- **FR-4.13** Every status-indicator icon and icon-only control is
  self-describing without relying on hover. It always carries an accessibility
  label so VoiceOver and assistive tech announce it; anything essential the user
  needs to understand or act on is also conveyed in visible words nearby or
  reachable as a named command (FR-8.3, FR-8.4); and a pointer tooltip is
  layered on top as a convenience for mouse users. *(Why: hover text explains an
  icon to pointer users but is invisible to keyboard, VoiceOver, and touch — it
  can enrich meaning, never carry it alone.)*
- **FR-4.14** Every thumbnail carries the two verdict toggles (FR-4.6) as
  translucent overlay buttons in the same visual family as the favorite heart
  (FR-4.4), so one tap or click marks or unmarks a photo — no context menu or
  long-press needed. The verdict toggle is unavailable while the photo is
  ignored (FR-4.8). Like the heart badge, they are the app's own controls
  floating over a photo, dressed as FR-8.5 requires there.

## 5. Learning taste (Duel tab)

- **FR-5.1** The user is shown two photos — "Which makes the better
  wallpaper?" — and picks the winner. Both are cropped to the same wide desktop
  shape the wallpaper will fill — the same on every device — so a judgment made
  on a phone means exactly what one made on the Mac means. The
  learned ranking judges that same crop, not the whole photo — important for
  panoramas, where the crop can look very different from the full photo. Both
  photos are fully visible at once, however small the screen.
- **FR-5.2** Ranking is learned entirely from the user's choices, over
  everything the app can quantify about a photo and the user has not switched
  off (FR-11.2) — how it looks, what the photo records of itself such as when
  and where it was taken, and anything else the app is able to measure
  (FR-3.8). That set is deliberately not enumerated
  here, and it grows as the platform and the app do: whatever the app can
  measure is a trait the user's choices may weigh, and measuring something
  only to reach a yes-or-no decision and then discarding it is not enough.
  Nothing is hard-coded: no trait counts for more or less than the user's own
  decisions imply. The same library, the same judgments and the same
  adjustments (section 11) always produce the same ranking, and photos are
  always compared on equal terms: nowhere — in a
  ranking, a duel, or any tally or threshold built from photos' standings — is
  a photo examined the app's current way weighed against one still examined an
  older way as though they had been examined alike. When the app's
  understanding of photos changes, it re-examines what it must, in the
  background, without costing the user a single judgment. The app notices such
  changes itself — including ones that arrive with a system update rather than
  with the app — never assuming its understanding stands still. Equal terms
  cuts both ways: photos examined alike may always be weighed together, so a
  change in the app's understanding never empties what the user sees — the app
  keeps serving the best picture its previous understanding supports until the
  new understanding is at least as complete, and every part of the app hands
  over together. A change that doesn't alter how photos are examined
  re-examines nothing: already-current analysis stays current.
- **FR-5.3** Every choice and verdict is remembered permanently — the user's
  invested judgment is never lost.
- **FR-5.4** Ranking starts from what the user has already said about their
  photos in Photos, so recommendations feel personal from the very first duel.
  A favorite is a trait among the others (FR-5.2): the app opens by taking it
  as a sign of a better wallpaper — an opening guess, like its reading of the
  photos below — and from there the user's duels alone decide how much a
  favorite counts, or whether it counts at all.
  What the user has said is folded in whenever the app learns of it — a
  favorite found by a later scan counts the same as one found by the first.
  Until the user has said anything at all — in Photos or in the app — the app
  orders by its own best reading of the photos, an opening guess only, which
  anything the user then says fully supersedes (FR-5.2). *(Why: no cold
  start.)*
- **FR-5.5** The app picks pairs it is most unsure about, avoids re-asking
  decided pairs, avoids near-identical pairs, and randomizes sides. *(Why:
  every click should teach the app as much as possible, without position
  bias.)*
- **FR-5.6** Duels deliberately probe a wider set than the album will hold, so
  the app also learns where the quality cutoff belongs — narrowing over time
  as that cutoff firms up.
- **FR-5.7** Besides picking a winner, the user can say "Both Are Great",
  "Both Are Bad", or Skip. Both record absolute quality that helps size the
  album. A "Both Are Bad" verdict additionally penalizes the ranking — teaching
  the app these photos are less desirable, as a duel loss does — while "Both Are
  Great" affects album size only, since good photos already rise by winning
  duels. Skip just moves on.
- **FR-5.8** The Duel tab shows how many choices the user has made, and a
  friendly empty state when there aren't yet two candidates to compare.
- **FR-5.9** Each duel card carries a visible ignore control (FR-4.8), distinct
  from "Both Are Bad", which judges quality rather than removing the photo.
- **FR-5.10** Every newly drawn duel pair reflects all judgments made so far,
  anywhere in the app. A pair already on screen when a judgment changes
  elsewhere may predate it — judging it is still valid, since the user judges
  the photos in front of them, not the bookkeeping behind them.
- **FR-5.11** Taste is learned from few choices: within a session's worth of
  duels the ranking visibly improves for photos the user has never been shown,
  not only for the ones they judged. How much the app can tell about a photo
  bounds how fast it can learn, so it looks as deeply as the device allows
  (FR-3.8). *(Why: a curator the user must train for a thousand clicks before it
  is useful is one they abandon at fifty.)*
- **FR-5.12** No judgment is a one-way door: whatever the user tells the app,
  they can take back or change — at latest in the moment after giving it, and
  where the judgment stays visible, for as long as it does — with the outcome
  as if the corrected judgment had always been the one given (FR-5.2).
  That moment is spent only by the next judgment, never by the user's gaze:
  looking elsewhere in the app and back finds the offer still standing.
  Correction is always reachable as a named command (FR-8.3, FR-8.4), never
  only a gesture. A correction is itself a judgment for FR-9's purposes: it
  travels wherever, and by whatever route, the judgment it corrects travels
  (FR-9.1) — and a correction that arrives after the judgment it corrects
  still wins. *(Why: judging is rapid by design (FR-5.11), and speed
  guarantees slips; a permanent record (FR-5.3) is only trustworthy if the
  moment of recording can survive a slipped finger.)*
- **FR-5.13** A trait may be derived rather than measured — what a photo
  records of itself, combined with knowledge the app itself supplies, such as
  where the sun stood given when and where the photo was taken. Two limits
  keep that honest: the knowledge is the app's own, or looked up about where a
  photo was taken — never about the photo itself — from the one source FR-1.5
  allows; and deriving a trait must never make the app pull down more of a
  photo than examining it already requires (FR-3.4). A lookup asks about each
  place once and remembers the answer, at the pace the source permits, and
  only as the user's network choices allow (FR-3.7); what cannot be looked up
  yet waits the way FR-3.4's deferred photos wait, and until it is complete
  the app ranks on what it already knows (FR-5.2). What a photo records too
  little to derive is not held against it (FR-3.8), and what is derived
  counts only as much as the user's own choices imply (FR-5.2).
- **FR-5.14** Where a photo was taken counts not only as a position on the map
  but as the places people name it by, as published geographic references
  name and bound them — or, where a reference gives a place only as a point,
  as the nearest such place — at every scale they name it — a town
  or park, a landscape or mountain range, a region, a country — the natural
  and the political alike. Natural places are known down to the landscapes
  people name locally — a range of hills, a forest, a valley — not only
  those a world map names. Where the network allows, the app also learns
  what Apple's maps call the place (FR-1.5, FR-5.13), and that name counts
  as one more of the places the photo is known by. Every photo that records where on land it was
  taken is known at three such scales at least, with no network (FR-9.3). A
  preference the user's choices reveal for one place carries to photos from
  it they have never judged, and a place barely judged leans on the larger
  places around it (FR-5.11). What the user's choices reveal about one place
  never reaches another except through the larger places both belong to.
  *(Why: people love a region, not a coordinate —
  "the Odenwald, but not Heidelberg; France, not the USA" — and a map
  position alone cannot tell two neighbouring places apart, or see two
  far-apart corners of one place as the same.)*

## 6. The wallpaper album (Export tab)

- **FR-6.1** The app maintains a Photos album named "Firnlight" holding the
  best set of the user's de-duplicated photos it can make at the chosen size —
  the best of their taste taken as a whole, not merely the top-ranked photos
  taken one by one. No place, scene, mood, season or anything else the app
  measures (FR-5.2) crowds the rest out: among photos the user's taste rates
  nearly alike, one unlike those already chosen wins over one more like them,
  while a photo the user's taste clearly rates higher never gives way to
  variety. Each sync reports the total plus how many were added and removed.
  *(Why: a taste learned photo by photo rewards whatever it likes most over
  and over — a user who loves the Odenwald still wants to see Patagonia, and
  a rotation of one place, however loved, goes stale.)*
- **FR-6.2** The album is ordered for visual variety, so that on "rotate in
  order" consecutive wallpapers look as different as possible. *(Why: avoid
  samey streaks of the same scene or mood.)*
- **FR-6.3** The user picks the album size with one slider running from a
  handful of photos to every candidate the library holds. The scale is
  proportional — a nudge changes the count by a fraction of it, not a fixed
  amount — and carries a few labeled marks at round counts so the unusual
  scale reads at a glance. The album's size is one number; every part of the
  interface that shows or sets it shows that number as it stands, unless the
  user is in the middle of naming a new one. The exact count is shown beside
  the slider and can be typed directly.
  The thumb moves freely, and equally freely on every platform: the marks
  are a scale to read the track by, never stops the thumb is confined to —
  every count is reachable by dragging, with one deliberate exception: the
  suggestion's mark gently catches the passing thumb (FR-6.4), so the one
  point that is easy to mean and hard to hit is easy to hit too.
- **FR-6.4** The app suggests a count: its estimate of how many photos are
  genuinely good enough to hang on the desktop, learned from the user's
  explicit quality judgments (FR-5.7, FR-4.7) — a duel choice says only which
  of two photos is the better one, and is no such judgment. Photos scoring
  like those judged bad never count toward the suggestion, even where the two
  kinds of judgment disagree; photos scoring like those judged great
  otherwise always do; where the judgments reach neither way, the shape of
  the user's own ranking decides — and where that shape is too slight to
  decide, the doubtful stretch stays out of the suggestion. The estimate is
  reported as it comes out, however small — even zero: no floor, rounding
  step, or presentation nicety readmits photos the judgments or the ranking's
  shape keep out, or hides a judgment's effect on the count — and the
  estimate is drawn from everything it speaks for: no working shortcut
  quietly narrows the pool it considers. An estimate
  below the album's working minimum (FR-6.3) is still reported truthfully,
  but the album itself never shrinks below that minimum; the slider's mark
  then sits at the minimum and is labeled as the minimum, not as the
  suggestion. Neither kind of judgment is ever without
  effect: each shapes the estimate from the first one given, without waiting
  for the other kind to exist. The suggestion is marked on the
  slider's scale; adopting it is moving the thumb onto the mark — there is no
  separate button. It is followed automatically until the user first sets a
  size of their own — by slider or by typing — and never overrides them after
  that (FR-6.12).
- **FR-6.12** The app remembers the choice **relative to the suggestion**,
  not as a count — as the same fraction of it, so a choice of half the
  suggested size stays half when the suggestion moves: when the suggestion
  shifts with new analysis and judgments, the set count shifts with it,
  preserving the user's strictness. When the suggestion sits below the
  album's working minimum (FR-6.4), the fraction is measured against that
  minimum — the smallest count the album actually takes — so the remembered
  standard never leans on a count the album cannot reach. A pool
  momentarily too small to honour that standard limits only what is shown,
  never what is remembered. The standard is the user's, not the device's: it
  counts on every device, like any other judgment (section 9). The album
  itself still changes only on sync (FR-6.10). *(Why: "half as many as you
  think" should be said once, not re-derived after every scan.)*
- **FR-6.5** Before syncing, the Export tab previews exactly the photos a sync
  would put in the album, in the album's actual order, in the same grid style
  as the Library tab. While the candidate pool is still loading, the tab shows
  a loading state rather than a fake or default count.
- **FR-6.6** After every sync, the app verifies the album really ended up in
  the requested order, and tells the user when it did not.
- **FR-6.7** *(macOS)* The Export tab explains how to point System Settings →
  Wallpaper at the album for automatic rotation. *(iPhone and iPad)* The app
  says plainly that
  wallpaper is set on the Mac, so the user never hunts for a button that cannot
  exist.
- **FR-6.8** If a sync into the album fails partway through, the app restores
  the album to its previous contents rather than leaving it empty or the
  user's live wallpaper rotation broken.
- **FR-6.9** The album survives being renamed by the user in Photos — a
  rename never orphans it or spawns a duplicate album on the next sync.
- **FR-6.10** The album changes only when the user asks for a sync. *(Why: the
  user's devices share one album, and unattended changes would let them undo
  each other's.)*
- **FR-6.11** A device that cannot yet see the Firnlight album says so and
  waits: the tab states it as a standing fact, before any attempt, and
  whatever cannot act for that reason shows it (FR-8.12) — the user never
  learns it first from a failed press.

## 7. Durability

- **FR-7.1** The user's judgments — every choice, verdict and exclusion —
  survive quitting, relaunching, and app updates; they are the one thing the app
  cannot rebuild for itself. What it can rebuild from the library, it may redo
  when it needs to, at no cost but time. Long-running work always resumes where
  it stopped.
- **FR-7.2** Rebuilding, upgrading, or installing a downloaded release never
  requires the user to re-grant Photos access.
- **FR-7.3** An update never costs the user accumulated work. A version that
  cannot read what an older one saved says so and leaves it intact, rather
  than starting empty or refusing to open.
  *(One sanctioned exception to FR-7.1–7.3: at 0.15.0 the app changed its name
  from Alpenglow to Firnlight, and macOS treats a renamed app as a new one — so
  that single update asked for Photos access once more and did not carry stored
  work across by itself. The cost was chosen deliberately, disclosed in the
  changelog, and is not a precedent; these requirements bind every other
  release.)*
- **FR-7.4** The user can copy everything they have decided off the device, and
  restore it — here or on another device. "Everything they have decided" is
  every decision section 9 gives cross-device meaning — the album-size
  standard (FR-6.12) and the user's adjustments (section 11) as much as any
  choice or verdict. *(Why: until judgments
  travel on their own (section 9), one lost container is a total loss.)*
- **FR-7.5** The user can discard what the app has learned and start their
  taste over, told first what goes and what stays. It never happens by
  accident. The user's adjustments (section 11) are set, not learned, and
  stay as set.

## 8. Native feel

- **FR-8.1** Firnlight follows Apple's Human Interface Guidelines for the
  platform it is running on, and returns the user to where they left off —
  active tab, scroll position, in-progress duel — on the next launch. Where
  the HIG requires, the app complies; where it only recommends, the
  recommendation binds everything the brief already calls for but never adds
  a capability on its own — that enters through a requirement of its own, or
  not at all (FR-8.10). *(Why: the HIG is the living definition of "native"
  on each OS; deferring to it keeps the app feeling like it belongs without
  this brief restating — and having to maintain — rules Apple already
  publishes and updates every release.)*
- **FR-8.2** The app always stays responsive: no action ever freezes the
  interface. Work that takes time runs out of the way behind live progress, and
  the rest of the app stays usable while it runs. *(Why: a frozen window with a
  spinning cursor looks broken and leaves the user with nothing to do — even
  honest waiting should never take the whole app hostage.)*
- **FR-8.3** *(macOS)* Firnlight has a standard menu bar that exposes its real
  commands as named menu items with correct enabled/disabled state and standard
  keyboard shortcuts — at least Quit (⌘Q), the three photo actions of FR-4.6
  (worded as their reverse when the photo already carries the verdict), the
  Library view switch (FR-4.9), stopping and resuming a run (FR-3.5), and
  album sync. *(Why: the
  menu bar is where macOS users look for a command first, and it names every
  action in words with a shortcut, so nothing essential lives only behind a
  right-click or an unlabeled icon.)*
- **FR-8.4** *(iPhone and iPad)* Every command is reachable by touch, and
  nothing lives only behind a gesture the user has to guess.
- **FR-8.5** Photos are never glass; controls always are. Thumbnails, duel
  cards and previews stay plain, and every control wears the platform's
  glass as FR-8.1 dictates — a control floating over a photo included. Text
  on glass stays legible over the user's brightest and darkest photos, in
  light and dark, and nothing the user needs to see is half-hidden under a
  bar.
- **FR-8.6** The app icon shows off everything the system's glass icons can do:
  depth between layers, a colour gradient, layers that blend and show through
  one another, a highlight placed as if lit from one direction, light bending
  and blurring as it passes through the glass, and a shadow beneath. It reads
  clearly in all six appearances the system draws — default, dark, clear light
  and dark, tinted light and dark — and at the smallest size it is ever shown.
  It is designed for the glass rendering the platforms it runs on actually
  draw; how an earlier generation of that rendering would show it is not a
  design target. *(Why: the app runs only where the newest rendering exists,
  and an icon tuned to look acceptable under both looks its best under
  neither.)*
- **FR-8.7** The interface holds still: a control only ever moves or resizes
  as the direct result of the user's own act. Whatever the app shows of its
  own accord while it works — however it takes shape: a wait, a status, a
  running count, a whole view's busy state — leaves every control exactly
  where and as big as it was, and is shown at all only when the wait is long
  enough to notice: near-instant work finishes silently. Which actions are
  offered may itself change as work starts and settles — stopping a run is
  rightly only on offer while one is going — but an action that changes does
  so in place, taking no neighbour with it. What arrives and
  stays — a result, a notice, a banner — may take room, pushing what follows
  it, but never the control whose use produced it. And room once granted is
  kept: work that will end by replacing what the user already sees — a fresh
  summary where the last one stands — leaves the old one showing until the
  new one is ready, never clearing it only to refill the space, so redoing
  something moves nothing at all. *(Why: the moment a
  target moves is usually the moment a hand is reaching for it; an interface
  that jolts of its own accord reads as broken, and a calm, stable frame is
  as much of what makes an app feel native as any control style.)*
- **FR-8.8** The app tells the user what it is and which one they have, in
  each platform's own place for that: on macOS a filled-in About box —
  Firnlight's icon and name, one sentence saying what it does, its true
  version, and a copyright line naming its author; on iPhone and iPad the
  same facts somewhere the user would naturally find them. The icon shown is
  the icon: the same rendering the system presents for the app everywhere
  else — Dock, Home Screen, app switcher — never a second, subtly different
  version of it; where a platform gives the app no way to present that exact
  rendering, the facts stand without an icon rather than beside an
  imitation. Nothing there is
  a template leftover or a placeholder. *(Why: About is where a user checks
  what they are running before reporting a problem or updating; an empty box
  or a stock "1.0" says nobody finished the app.)*
- **FR-8.9** Firnlight's version follows Semantic Versioning (semver.org),
  read for an app whose public API is what its user knows how to do: the
  major number marks a release that changes what the app is or asks the user
  to relearn something, minor adds, patch only fixes, and it stays at
  0.minor.patch until the user declares it fit for a first real release.
  Every user-visible change bumps it, the version shown is the one running,
  and no two different builds ever present the same version and build
  number. *(Why: a version is the one handle user and author share when
  something must be identified — "which Firnlight does this happen in?" —
  and it only works if it is truthful and moves with the app.)*

- **FR-8.10** The interface holds only what this brief calls for: every
  control, view, and adornment traces back to a requirement, and no two
  controls in one place do the same job — where several could, the one that
  serves the whole range of the task stays and the others are left out.
  *(Why: an unasked-for control is not a free extra — it is one more thing to
  read, reach past, and maintain, and two ways to do the same thing make each
  other harder to understand.)*
- **FR-8.11** Text never collides with text: no label, badge, or mark is ever
  drawn over another, at any window size, text size, or data the app can
  reach. When space runs short, something yields — moves, abbreviates, or
  goes — rather than overlaps. *(Why: two labels printed over each other read
  as neither; a layout is only correct if no reachable state breaks it.)*
- **FR-8.12** No failure is silent. The app never claims a success it did not
  achieve, and never shows lost work as an empty state. A control that offers
  itself as available does what it offers; one that cannot act right now shows
  itself unavailable. *(Why: an empty grid otherwise means both "nothing yet"
  and "your work is gone", and a button that answers a press with nothing is
  the same lie in miniature.)*
- **FR-8.13** The app is learned from itself: what each control will do — and
  how it differs in consequence from its neighbours (FR-4.7 vs FR-4.8 above
  all) — is discoverable from the interface before the act, on every platform,
  in the forms FR-4.13 governs, for every control alike, named or icon-only —
  a control's name states its act, never its consequence — and by routes that
  reach pointer, keyboard and touch alike; and every state the app can
  be in says on-screen what it means and what the user can do about it. No
  manual, release note, or prior acquaintance is ever required. *(Why: an app
  distributed as a download has no salesperson and no training; the screen is
  the only teacher the user ever meets, and a feature the screen cannot teach
  may as well not exist.)*

## 9. Across the user's devices

- **FR-9.1** A judgment made on one device counts on all of them, against the
  same photo: the user trains one taste, not one per device. The user's
  adjustments (section 11) are theirs in the same way, not the device's: one
  made on one device counts on all of them.
- **FR-9.2** A photo that has not reached this device yet keeps everything the
  user decided about it: those judgments take effect the moment it arrives.
- **FR-9.3** Everything works with no network and with no iCloud account at
  all. Devices catch up later, and no judgment is ever lost because two of them
  were used apart.

## 10. Distribution

- **FR-10.1** Firnlight is available as a free download from GitHub
  Releases, alongside its public source under an open license — never
  gated behind a store account, a paid tier, or a build step the user has
  to run themselves.
- **FR-10.2** A downloaded release launches. Without a paid developer
  account there is one unavoidable warning — Gatekeeper flagging an
  unidentified developer — and the release always ships the one
  instruction that clears it, never a silent failure to open. That it
  launches is verified before publishing, never inferred from a successful
  build. *(Why: friction the user can't avoid is fine; friction they aren't
  warned about isn't.)*
- **FR-10.3** Every release carries its changelog section (FR-10.9), and the
  version it names is the one the running app reports (FR-8.9) — never
  released ahead of or behind it.
- **FR-10.4** Nothing personal to the developer's own machine or accounts —
  file paths, credentials, tokens, or other data that identifies them or
  their setup rather than the project — is ever tracked in the public
  repository. The repository enforces this check itself, on every push,
  wherever the push comes from — including a fresh clone where nothing was
  set up first: a failing push is refused, or failed by the repository's own
  automation the moment it lands, rather than relying on anyone to remember —
  not fixed once and forgotten. The repository never claims an enforcement it
  does not have. *(Why: a public repo is written once and read forever; a
  personal detail committed today is exposed the moment it's public, however
  long ago it was written.)*
- **FR-10.5** The public repository publishes only work that is the
  project's own to publish. Material authored by others — code, tooling
  content, documentation, development aids — is never redistributed inside
  it, whatever license it carries; the repository instead carries the means
  to obtain such material from where its authors chose to publish it. A
  fresh clone, after following the repository's own setup instructions,
  builds and is developed the same way — with the same tooling and the same
  working practices — as on the machine the project grew on. The one
  exception is reference data about the world — maps, and the names and
  borders of places — that the app needs in order to work: wherever its
  license allows, the app may carry it inside itself or fetch it for itself,
  and credits it as its authors ask, alongside the facts FR-8.8 gives about
  the app. The repository still only carries the means to obtain it. *(Why:
  the right to publish someone's work belongs to its author, and a
  repository that only works where it was born is not meaningfully
  public.)*
- **FR-10.6** Change reaches the public repository by GitHub flow, as GitHub
  documents it, so that someone familiar with common open-source practice
  can tell at a glance where the current state lives and how change arrives.
  *(Why: for a public project, the development process is part of the
  interface; a bespoke process taxes every contributor after the first.)*
- **FR-10.7** Everything tracked in the repository is written for any
  contributor on their own machine: no tracked file states, or depends on,
  facts true only of the developer's particular computer, devices, or
  installed tools. What only one machine needs lives on that machine, not
  in the repository. *(Why: a public repository is every contributor's
  working instructions; a fact about one person's setup is noise at best
  and a wrong instruction at worst.)*
- **FR-10.8** The app tells the user when a newer release exists and how to
  get it — only with their agreement, and reporting nothing about them or
  their library. *(Why: outside a store there is no other route from a
  published fix to the person it fixes something for.)*
- **FR-10.9** Every public-facing document in the repository — the front
  page, the changelog, the license, and any later addition of their kind —
  follows a recognized, published standard for that kind of document, named
  where the document is maintained. Every part the standard offers is
  present, optional or not, unless another requirement excludes it; within
  each part, each fact is said once — in the one document whose job it is,
  referenced from the others — and nothing pads beyond what a reader
  deciding whether to use the app needs. *(Why: a bespoke format taxes every
  reader the way a bespoke process taxes every contributor (FR-10.6), and
  bulk taxes them just as surely — a front page nobody finishes reading
  informs nobody.)*
- **FR-10.10** Distributed outside a store, the repository's front page is
  the app's store page, and it is judged as one: a stranger reading it top
  to bottom — on whatever screen they arrive on — meets one story that
  gives them a reason to want the app before it asks anything of them,
  told with the app's icon (held to FR-8.8's rule) and the journey through
  the app in pictures: each legible at the size that screen actually gives
  it, enough to show the journey, few enough to skim, showing the release
  they accompany, never a look the app no longer has. *(Why: a store page
  is where a user judges whether an app is real, finished, and worth their
  download; words cannot show that, a stale or mocked-up picture is a
  false promise, and a picture too small to read shows nothing at all.)*

## 11. The user's own adjustments

- **FR-11.1** Every line the app draws about photos is the user's to move.
  Wherever the app decides something about a photo by a standard of its own —
  what is worth considering (FR-2.1), what is set aside (FR-3.1), what counts
  as the same shot (FR-4.2), how readily the album trades rank for variety
  (FR-6.1) — the app's settings show that standard in the user's own terms,
  beside the value the app ships with, and let the user change it. The
  standards are deliberately not enumerated here: a line the app draws about
  photos and does not show there is a defect. A rule this brief itself sets
  about photos — that a candidate is wide, that a screenshot is set aside —
  is not a line of the app's own and stays as the brief sets it; where the
  app decides how such a rule applies by a standard of its own, that
  standard is a line. What governs how the app works
  rather than what it decides about photos — its pace, its care for battery
  and network (FR-3.6, FR-3.7, FR-5.13), the shape of its interface (FR-8.1),
  how it learns from the user's choices (FR-5.2) — is not offered; nor is
  anything the user already sets elsewhere (FR-6.3), nor the desktop shape
  every judgment was made against (FR-5.1). A changed standard is a change in
  the app's understanding of photos and is carried out as FR-5.2 requires of
  any such change: only the work the change calls for is redone — the whole
  library re-examined if it must be — at no cost to any judgment (FR-5.3).
  The setting says what a change will set in motion before the user commits
  to it (FR-8.13). The album follows at the next sync (FR-6.10). Each
  standard shows whether it differs from the shipped value, and one command
  returns them all to it. *(Why: the app's lines are one author's guesses,
  tuned against one library; a user whose library disagrees should not have
  to wait for a release to say so.)*
- **FR-11.2** The user can see what their ranking is made of, and choose what
  it may be made of. The app's settings list every trait the ranking weighs
  (FR-5.2) — one entry per thing a person would name, not per number the app
  keeps, so every place the ranking knows by name (FR-5.14) is an entry of
  its own — each in the user's own terms, told apart from every other, with
  how much it currently counts in the user's own ranking and, where it leans
  one way, whether for or against. The list is always complete, growing as
  the traits and the library do, and is ordered by name or by how much each
  entry counts, as the user chooses. Each entry carries a switch. A trait
  switched off counts for nothing in the ranking, and that is all the switch
  changes: the trait is still measured, still decides whatever FR-3.1 has it
  decide, and still counts toward the album's variety (FR-6.1, FR-6.2). A
  place switched off is silent only as itself — the larger places around it
  still count (FR-5.14). The ranking follows at once, everywhere, as after
  any judgment (FR-4.5, FR-5.10), and the album at the next sync (FR-6.10).
  Switching a trait back on gives exactly the ranking the user's judgments
  imply with it, as if it had never been off (FR-5.3). The user can always
  see which traits are off, and bring up only those. *(Why: a taste a machine
  has learned is only the user's own if they can see what it took from their
  choices — which places, which qualities — and overrule it where it latched
  onto something they never meant, such as the season their favourite trip
  happened to fall in.)*

## Parked (deferred, or not currently possible)

- The iCloud transport behind section 9 and FR-6.12: judgments, the
  album-size standard and the user's adjustments (section 11) are held ready
  to travel, but carrying them needs an
  iCloud entitlement the app's current signing cannot have. Until it can,
  each device keeps its own copy and no judgment is lost — the fallback
  FR-9.3 demands anyway.

- Other languages: the app is English throughout, and nothing is designed to
  be translated.

- Auto-leveling the horizon if the app ever sets wallpapers directly rather
  than via the album.
- Using a "good" verdict as an *upward* ranking signal (today only bad verdicts
  train the ranking — downward; good verdicts calibrate album size only).
- A "shared library" badge on photos from the iCloud Shared Photo Library: the
  system exposes no supported way to tell whether a photo belongs to it (the
  legacy Shared Albums signal is a different feature and would mislabel photos).
- Setting or rotating wallpaper from iPhone or iPad: no supported way exists for
  an app to touch wallpaper there, which is why the album is the finish line on
  those platforms (FR-6.7).
- Carrying the album's running order to another device: how an album is sorted
  on a given device is a Photos setting the user owns, which apps cannot read or
  change (FR-6.2).
