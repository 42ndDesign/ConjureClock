-- Run by the addon-ci smoke test before ConjureClock loads (see 42ndDesign/addon-ci).
--
-- ScanBags loops over `NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4`. The fake
-- client turns unknown constants into stubs, which aren't numbers, so give it the
-- bag constants the way a Classic-era client has them: NUM_BAG_SLOTS only.
NUM_BAG_SLOTS = 4
AddonCI.noStub.NUM_TOTAL_EQUIPPED_BAG_SLOTS = true
