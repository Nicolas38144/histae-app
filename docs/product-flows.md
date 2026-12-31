# Product flows

Use this guide to find a flow in the running app. The [architecture guide](../ARCHITECTURE.md) shows
where those flows live in the code.

## Registration and consent

New users prepare their profile and discovery preferences in memory, review the four consent
documents, then enter their phone number and SMS code. Terms and the privacy notice are
required. Users must select their sex on the profile step. Partner preferences remain
optional. Sensitive data and location are independent optional choices. Without
sensitive-data consent, the app discards sex and preferences before requesting a code.
If the user then opts in before profile creation, they must select their sex again.
The [document reader](api.md#read-the-exact-text) loads the edition shown on the form.
The website lists the two additional informational policies. Neither requires a checkbox.
Returning users go straight to phone verification.
Both flows show the same code-send response to protect account membership.

After verification, the app rereads the legal documents before submitting choices and creating the
profile and preferences. It preserves an existing account. An interrupted save can resume after checking
current server state. Terms and the privacy notice remain separate from consent to sensitive-data use
and location. The latter choices can be withdrawn from privacy settings. OS location permission is
requested separately.

Declining an optional permission still allows account creation. Account settings, privacy
requests and support remain available. Discovery depends on the eligibility returned by the API.

## Profile and Feed

A user whose sex has never been provided may enter it once after accepting sensitive-data consent
and receiving an unlocked profile. When the server indicates that identity is locked, contact
support after withdrawal and reacceptance to request a verified administrative correction.
Changing a biography is independent of every identity field and uses a separate editor action.

The profile contains identity, an introduction, traits and up to three ordered answers. Saving answers
replaces the list. Owners see moderation state, while public views use the approved text. The owner's
preview shows their photo with a reminder that it stays private in the Feed.

Choose a photo from the camera or gallery to open the crop screen and see how it will look as an
avatar. The crop is staged locally until you save. A private photo and a valid area are among the
requirements for using the Feed. If the area expires, the Feed explains how to update it. You can also
update your location from the Feed menu after a move. Distances are approximate. Pausing discovery
hides new profiles and likes while leaving conversations available.

The reading delay unlocks like and pass. The buttons provide the same actions as double tap to like and
the upward gesture at the end of a profile to pass. Reporting and blocking remain available during
reading. A mutual like becomes a match after the API confirms it.

After the last available profile, the Feed shows an empty state. Pull down to check for more profiles.
This refresh uses the current location. Preferences remain accessible from the toolbar. For eligible
Free accounts, an available sponsored card can appear between profiles at the interval supplied by the
API. Skipping it leaves the next profile unreviewed. Premium users have an ad-free Feed.

## Conversations and photos

Matches shows recent conversations with unread counts and access to archives. While a conversation
awaits continuation, the chat preserves the history and offers confirmation from the composer area. A
user can continue with an eligible credit or subscription. Sending becomes available again once the API
reports that both people have agreed. Archive, expiry and action availability follow the server's status
and deadlines.

Messages stay pending until the server acknowledges them. You can keep typing while a message sends.
If the connection drops, the app can resume the same send using the saved text and request key. See
[message storage and recovery](../ARCHITECTURE.md#message-drafts-and-sends).

Both people must agree before the app shows shared photos. Either can withdraw, which removes both
shared views and leaves the conversation available. Replacing a profile photo updates eligible shares.
Tapping the partner's name opens their profile. From shared-photo details, Back returns to the
conversation. Blocking and ending a match are separate actions.

## Credits and subscriptions

Matches provides a credit summary and a link to Credits. The app shows included and ad-earned credits
separately and takes balances, eligibility and limits from the API. Eligible Free users can watch a
rewarded video when stock allows it. A reached weekly continuation cap sends the user to subscriptions.
UMP manages advertising preferences, and only a verified reward adds a credit.

Google Play and StoreKit present prices and handle checkout. If the store price, period, product or
base plan changes during confirmation, select the updated offer and confirm again before checkout.
Restoration verifies the existing account
association. Users manage subscriptions in their purchase store.

## Help, notifications and privacy

The Feed guide appears when discovery first becomes usable and is available again from Help in Profile.
Support and privacy requests have their own threads. Notification settings include account-wide
categories and discreet display. A conversation can be muted for a limited period or indefinitely while
retaining unread counts. A device opt-out survives consent changes for the same account. When several
notifications are tapped during a session check, the latest destination opens after verification.
A server cooldown delays the check. Signing out clears the destination.

In Privacy settings, users can review consents, sessions, devices and blocked accounts, request a
correction, export their data or delete their account. Withdrawing a required consent can pause
discovery while leaving these controls available. Exports create a temporary file that users can
share. Backgrounding discards an unshared file. A file in the system share sheet stays available
until sharing ends and the app returns. Once the server accepts deletion, it closes account access and continues erasure in the
background. If the response is lost, the app signs out locally and says that acceptance still needs
confirmation.
