--!strict

-- This disabled, repo-owned bridge replaces the imported deployment script so
-- it cannot mutate authored UI before HelmetVisorHUDController initializes.
script:SetAttribute("RuntimeOwner", "HelmetVisorHUDController")
