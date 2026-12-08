# Product flows

[Documentation](README.md#documentation) · [Architecture](ARCHITECTURE.md)

## Registration and consent

Sign-up collects the profile, discovery preferences and four consent choices before phone verification.
The draft stays in memory during the flow. Sex requires an explicit selection. Returning users go
straight to phone verification. Both flows use a generic code-send response to protect account
membership.

After verification, the app rereads the legal documents before submitting choices and creating the
profile and preferences. It preserves an existing account. An interrupted save can resume after checking
current server state. Terms and the privacy notice remain separate from consent to sensitive-data use
and location. The latter choices can be withdrawn from privacy settings. OS location permission is
requested separately.

## Profile and Feed

The profile contains identity, an introduction, traits and up to three ordered answers. Saving answers
replaces the list. Owners see moderation state, while public views use the approved text. The owner's
preview shows their photo with a reminder that it stays private in the Feed.

A private photo and valid discovery area are among the Feed prerequisites. The Feed keeps working
while the area is valid. When an update is needed, it explains why and offers the location action.
The same action is available in the Feed menu after a move. Candidate distances are approximate.
Camera or gallery selection opens a crop with a live avatar preview. Confirming the crop stages the
image. Save uploads it. Pausing discovery hides new profiles and likes while keeping conversations
accessible.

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

Messages in flight keep their pending status until acknowledged. The composer remains editable, and
interrupted sends can resume using the original intent. See
[message queue ownership](ARCHITECTURE.md#state-and-navigation) before changing this behavior.

Both people must agree before the app shows shared photos. Either can withdraw, which removes both
shared views and leaves the conversation available. Replacing a profile photo updates eligible shares.
Tapping the partner's name opens their profile. From shared-photo details, Back returns to the
conversation. Blocking and ending a match are separate actions.

## Credits and subscriptions

Matches provides a credit summary and a link to Credits. The app shows included and ad-earned credits
separately and takes balances, eligibility and limits from the API. Eligible Free users can watch a
rewarded video when stock allows it. A reached weekly continuation cap sends the user to subscriptions.
UMP manages advertising preferences, and only a verified reward adds a credit.

Google Play and StoreKit present prices and handle checkout. Restoration verifies the existing account
association. Users manage subscriptions in their purchase store.

## Help, notifications and privacy

The Feed guide appears when discovery first becomes usable and is available again from Help in Profile.
Support and privacy requests have their own threads. Notification settings include account-wide
categories and discreet display. A conversation can be muted for a limited period or indefinitely while
retaining unread counts. Account preferences operate within the device's OS permission and app opt-out.

Privacy groups document choices, sessions, devices, blocks, requests, export and account deletion.
Account corrections are handled through requests. Withdrawal can make discovery unavailable while
account controls remain accessible. Export creates a temporary copy for explicit sharing. Accepted
deletion closes access while cleanup proceeds. If the submission result is uncertain, the app closes
local access without claiming erasure has finished.
