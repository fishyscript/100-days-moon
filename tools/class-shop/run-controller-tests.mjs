// Reuse the storage-independent packet/scheduler doubles in the boundary runner.
process.argv[2] = 'controller';
await import('./run-profile-tests.mjs');
