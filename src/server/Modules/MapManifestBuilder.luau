--!strict

-- Compatibility entrypoint retained for existing systems and tests. V3 owns
-- the complete deterministic manifest independently from terrain write order.
return require(script.Parent.WorldManifestBuilderV3)
