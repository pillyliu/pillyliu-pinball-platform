import assert from 'node:assert/strict';
import test from 'node:test';
import { cardArtworkCandidates, type LibraryGame } from '../src/lib/libraryData';

test('selected edition uses approved artwork at every size', () => {
  const game = {
    backglassOverrideUrls: ['/pinball/images/backglasses/selected_1400.webp'],
    primaryImageLargeUrl: 'https://img.opdb.org/selected-large.jpg',
    primaryImageUrl: 'https://img.opdb.org/selected-medium.jpg',
  } as LibraryGame;
  const candidates = cardArtworkCandidates(game);
  assert.equal(candidates[0], game.backglassOverrideUrls?.[0]);
  assert.ok(candidates.every((url) => !url.includes('img.opdb.org')));
});

test('older cached catalogs without an override layer still render OPDB artwork', () => {
  const game = {
    primaryImageLargeUrl: 'https://img.opdb.org/selected-large.jpg', primaryImageUrl: null,
  } as LibraryGame;
  assert.equal(cardArtworkCandidates(game)[0], game.primaryImageLargeUrl);
});
