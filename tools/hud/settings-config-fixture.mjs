import fs from 'node:fs';

// Reuse the production settings table without loading unrelated engine config.
export function settingsConfigFixture() {
  const source = fs.readFileSync('src/shared/Config/FoundationConfig.luau', 'utf8');
  const settings = source.match(/\n\tSETTINGS = (table\.freeze\(\{[\s\S]*?\n\t\}\)),/);
  if (!settings) throw new Error('Missing FoundationConfig.SETTINGS table');
  return `GameConfig.FOUNDATION = GameConfig.FOUNDATION or {}\nGameConfig.FOUNDATION.SETTINGS = ${settings[1]}`;
}
