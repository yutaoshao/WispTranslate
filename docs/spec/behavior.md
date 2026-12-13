# Selection translation

1. With Accessibility permission, a drag of at least five points or a double-click in another app triggers an Accessibility read. Ignore empty text, missing focused elements and controls marked secure or protected. Without permission, request access and exit.
2. Show a nonactivating button near the pointer on its display. Never send a selection on mouse-up. Another selection, outside click, outside scroll, Escape or app switch dismisses the panel and cancels pending output.
3. Only explicitly listed apps can offer the button when text is unavailable. On click, recheck focus, try Accessibility again, then issue Copy if needed. Reject unchanged clipboard contents. Attempt to restore the previous data after a successful text copy.
4. On click, read the local configuration and Keychain item. Send only the selection and translation instructions to the configured Chat Completions endpoint. Require HTTPS except for loopback. Reject redirects and incomplete streams. Surface failures in the panel.
5. Use the system's first preferred language as the translation target unless target_language is configured. The interface uses Chinese for zh and English otherwise, with a separate interface override.
6. Stream the result in place. Allow scrolling long translations and copying only completed output. Never write translation history to disk.

## Manual acceptance

In a browser, a text editor and a selectable PDF, select a word and then a paragraph. Check focus, button placement at screen edges, first streamed text, copying, dismissal and cancellation during a request. Check a password field and a plain click produce no button. Repeat with an invalid model, a language override and an explicitly opted-in fallback app. Confirm no request is sent before clicking. Use disposable text and clipboard contents.
