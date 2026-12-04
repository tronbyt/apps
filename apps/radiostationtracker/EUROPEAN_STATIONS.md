# European station checks

Feed results reflect the November 30, 2026 checks. The verified music stations are in the real-station dropdown. The other results below are saved for follow-up.

## Verified music

| Provider | Stations | Track metadata |
| --- | --- | --- |
| Radio France | Mouv’, FIP, FIP Rock, FIP Jazz, FIP Groove, FIP Monde, FIP Nouveautés, FIP Reggae, FIP Métal | Active song windows. The most recently started song wins when windows overlap. FIP Jazz displayed `NO DATA` when the feed contained only expired windows, then rendered a track on recheck. |
| BBC | Radio 1Xtra, Radio 2, Radio 3, Radio 3 Unwind, Asian Network, Radio 1 Dance, Radio 1 Anthems, Radio Scotland | At least one song marked current during testing. |
| BBC | Radio 1, Radio 6 Music | Recent tracks during testing. The adapter prefers a current track when any BBC service marks one current and otherwise accepts tracks labeled 15 minutes ago or less. |
| RadioKing | Couleurs Jazz Radio, Le Mellotron, Leipzig Beatz, Radio Doudou | Separate artist and title with active start and end times. The adapter skips duplicate artist and title values, as observed in one Leipzig Beatz item. |

The [Radio France player listing](https://developers.radiofrance.fr/doc/en/tutorial-by-example/list-locals-and-webradios), [BBC services list](https://help.bbc.com/hc/en-us/articles/42652680528659-Update-on-access-to-BBC-Sounds-outside-the-UK), and [RadioKing station directory](https://fr.welove.radio/) can help identify further feeds. Check the actual station response before enabling a new entry.

One live FIP song row put Duke Ellington in the title field and “Non-Violent Integration” in the artist field. Surrounding entries followed the expected field order. The adapter uses the feed's labeled fields. [Smithsonian score catalog](https://americanhistory.si.edu/ko/collections/archival-item/sova-nmah-ac-0415-ref1731)

## Shows, schedules, or DJ sets

| Provider | Station | Feed ID | Observed metadata |
| --- | --- | --- | --- |
| Radio France | France Inter | `1` | Program and schedule rows |
| Radio France | franceinfo | `2` | Program and schedule rows |
| Radio France | France Culture | `5` | Program and schedule rows |
| BBC | Radio 4 | `bbc_radio_fourfm` | Current program from the broadcasts endpoint. The music endpoint was empty. |
| RadioKing | Tsugi Radio | `tsugi-radio` | Timed show title |
| RadioKing | Radio Olympiades | `radio-olympiades` | DJ set title |

## Stale

| Provider | Station | Feed ID | Observed metadata |
| --- | --- | --- | --- |
| Radio France | France Musique | `4` | Schedule rows several hours out of date on repeat checks |
| RadioKing | Fréquence Verte 92.8 FM | `frequence-verte-92-8-fm` | Old entry with a forced station slogan |

## No data or unavailable

| Provider | Station | Feed ID | Observed result |
| --- | --- | --- | --- |
| Radio France | FIP Pop | `78` | HTTP 404 at the sampled ID |
| Radio France | FIP Hip-Hop | `95` | HTTP 404 at the sampled ID |
| BBC | Radio Cymru | `bbc_radio_cymru` | Empty music results |
| BBC | Radio Ulster | `bbc_radio_ulster` | Empty music results |
| BBC | Radio Wales | `bbc_radio_wales_fm` | Empty music results |
| RadioKing | StereoChic | `radiostereochic` | HTTP 404 at the sampled ID |
| RadioKing | Cool Radio UK | `cool-radio-uk1` | HTTP 404 at the sampled ID |

## Track timing or classification needs review

| Provider | Station | Feed ID | Observed metadata |
| --- | --- | --- | --- |
| Radio France | FIP Électro | `74` | Expired songs followed by a timed entry that resembled a bumper |
| RadioKing | Azur FM | `azur-fm-67` | Active feed with changing artist and title. End time missing. |
| RadioKing | Slowly Radio | `slowlyradio` | Recent artist and title. End time missing. |
| RadioKing | Tropiques FM | `tropiques-fm` | Combined artist and title. End time missing. |
| RadioKing | Lyon Demain | `lyon-demain` | Long item with separate fields. Verify whether the feed mixes songs and spoken segments. |
