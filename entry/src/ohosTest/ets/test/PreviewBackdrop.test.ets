import { describe, it, expect } from '@ohos/hypium';
import {
  DEFAULT_PREVIEW_BACKDROP,
  PREVIEW_BACKDROP_BLUR,
  PREVIEW_BACKDROP_KEYS,
  PREVIEW_BACKDROP_NONE,
  PREVIEW_BACKDROP_PAGE,
  isValidPreviewBackdropKey,
  normalizePreviewBackdropKey
} from '../../../main/ets/common/PreviewBackdrop';

export default function previewBackdropTest() {
  describe('PreviewBackdropTest', () => {
    it('acceptsThreePreviewBackdropKeys', 0, () => {
      expect(PREVIEW_BACKDROP_KEYS.length === 3).assertTrue();
      expect(isValidPreviewBackdropKey(PREVIEW_BACKDROP_PAGE)).assertTrue();
      expect(isValidPreviewBackdropKey(PREVIEW_BACKDROP_BLUR)).assertTrue();
      expect(isValidPreviewBackdropKey(PREVIEW_BACKDROP_NONE)).assertTrue();
      expect(DEFAULT_PREVIEW_BACKDROP === PREVIEW_BACKDROP_NONE).assertTrue();
    })

    it('fallsBackToNoneForUnknownKeys', 0, () => {
      expect(isValidPreviewBackdropKey('')).assertFalse();
      expect(isValidPreviewBackdropKey('dark')).assertFalse();
      expect(isValidPreviewBackdropKey('swipe')).assertFalse();
      expect(isValidPreviewBackdropKey('hideGrid')).assertFalse();
      expect(isValidPreviewBackdropKey('PAGE')).assertFalse();
      expect(normalizePreviewBackdropKey('')).assertEqual(PREVIEW_BACKDROP_NONE);
      expect(normalizePreviewBackdropKey('dark')).assertEqual(PREVIEW_BACKDROP_NONE);
      expect(normalizePreviewBackdropKey('hideGrid')).assertEqual(PREVIEW_BACKDROP_NONE);
      expect(normalizePreviewBackdropKey(PREVIEW_BACKDROP_PAGE)).assertEqual(PREVIEW_BACKDROP_PAGE);
      expect(normalizePreviewBackdropKey(PREVIEW_BACKDROP_BLUR)).assertEqual(PREVIEW_BACKDROP_BLUR);
      expect(normalizePreviewBackdropKey(PREVIEW_BACKDROP_NONE)).assertEqual(PREVIEW_BACKDROP_NONE);
    })
  })
}
