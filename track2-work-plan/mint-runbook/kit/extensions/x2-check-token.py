#!/usr/bin/env python3
"""Check X2 private-object export policy through the PKCS#11 API."""
import getpass
import sys

import PyKCS11 as p11

library = p11.PyKCS11Lib()
library.load(sys.argv[1])
slots = [slot for slot in library.getSlotList(tokenPresent=True)
         if library.getTokenInfo(slot).label.strip() == 'Track2X2']
if len(slots) != 1:
    sys.exit('Expected exactly one initialized Track2X2 token.')
session = library.openSession(slots[0])
try:
    session.login(getpass.getpass('Enter token PIN: '))
    keys = session.findObjects([(p11.CKA_CLASS, p11.CKO_PRIVATE_KEY),
                                (p11.CKA_LABEL, 'issuer'), (p11.CKA_ID, (1,))])
    if len(keys) != 1:
        sys.exit('Expected exactly one X2 issuing private object.')
    key = keys[0]
    attrs = session.getAttributeValue(key, [p11.CKA_SENSITIVE, p11.CKA_EXTRACTABLE,
                                            p11.CKA_NEVER_EXTRACTABLE])
    if attrs != [True, False, True]:
        sys.exit('Private-object attributes did not match the X2 policy.')
    try:
        private_values = session.getAttributeValue(key, [p11.CKA_PRIVATE_EXPONENT])
    except p11.PyKCS11Error as exc:
        if exc.value != p11.CKR_ATTRIBUTE_SENSITIVE:
            raise
    else:
        if private_values != [None]:
            sys.exit('Unexpectedly readable private-key data; the test failed.')
    print('PASS: token key is sensitive and non-extractable; its private exponent is unreadable.')
finally:
    session.closeSession()
