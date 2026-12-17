import test from 'node:test';
import assert from 'node:assert/strict';
import {
  isAllowedRasterIconFile,
  sanitizePlainText,
  sanitizeSafeExternalUrl,
  sanitizeSafeImageUrl,
  sanitizeSafeWindowOpenUrl,
  validateEmailInput,
  validatePasswordInput,
} from '../src/utils/inputSecurity';
import {
  encryptDiagnosticPayload,
  redactSensitiveText,
} from '../src/utils/safeErrorLogger';
import {
  detectImageMimeFromMagicBytes,
  MAX_IMAGE_UPLOAD_BYTES,
  validateImageUploadFile,
} from '../src/utils/imageOptimizer';

test('Input Security: sanitizes script tags, HTML tags, and control characters', () => {
  assert.equal(
    sanitizePlainText('  Lembah <script>alert(1)</script><b>Harau</b>\u0000  '),
    'Lembah Harau'
  );
});

test('Anti-XSS: blocks javascript:, data:image/svg+xml, and SVG icon uploads', () => {
  assert.equal(sanitizeSafeExternalUrl('javascript:alert(1)', 'https://fallback.id/'), 'https://fallback.id/');
  assert.equal(sanitizeSafeExternalUrl('https://sumbar.antaranews.com/berita'), 'https://sumbar.antaranews.com/berita');

  assert.equal(sanitizeSafeWindowOpenUrl('javascript:alert(1)'), null);
  assert.equal(sanitizeSafeWindowOpenUrl('data:image/svg+xml;base64,PHN2Zz4='), null);
  assert.equal(sanitizeSafeWindowOpenUrl('blob:http://localhost:3000/abc-123'), 'blob:http://localhost:3000/abc-123');
  assert.equal(sanitizeSafeWindowOpenUrl('/uploads/kyc/ktp.jpg'), '/uploads/kyc/ktp.jpg');

  assert.equal(sanitizeSafeImageUrl('data:image/svg+xml;base64,PHN2Zz4='), null);
  assert.equal(sanitizeSafeImageUrl('javascript:alert(1)'), null);
  assert.equal(sanitizeSafeImageUrl('data:image/png;base64,iVBORw0KGgo='), 'data:image/png;base64,iVBORw0KGgo=');
  assert.equal(sanitizeSafeImageUrl('/assets/icons/ikon-peta/pin_gunung.png'), '/assets/icons/ikon-peta/pin_gunung.png');

  assert.equal(isAllowedRasterIconFile({ name: 'evil.svg', type: 'image/svg+xml' }), false);
  assert.equal(isAllowedRasterIconFile({ name: 'evil.svg', type: '' }), false);
  assert.equal(isAllowedRasterIconFile({ name: 'icon.png', type: 'image/png' }), true);
  assert.equal(isAllowedRasterIconFile({ name: 'icon.webp', type: 'image/webp' }), true);
});

test('Auth Validators: enforces email format and password complexity (10+ upper/lower/digit)', () => {
  assert.equal(validateEmailInput('Admin@WISGO.id').normalized, 'admin@wisgo.id');
  assert.equal(validateEmailInput('bukan-email').valid, false);
  assert.equal(validatePasswordInput('1234567').valid, false);
  assert.equal(validatePasswordInput('12345678').valid, true);
  assert.equal(validatePasswordInput('lemah1234', { requireComplexity: true }).valid, false);
  assert.equal(validatePasswordInput('KuatSekali2026', { requireComplexity: true }).valid, true);
});

test('Safe Error Logger: redacts Bearer/JWT/password tokens and encrypts via AES-GCM', async () => {
  const redacted = redactSensitiveText('Error Bearer abc.def.ghi password=rahasia');
  assert.equal(redacted.includes('rahasia'), false);
  assert.equal(redacted.includes('abc.def.ghi'), false);

  const encrypted = await encryptDiagnosticPayload('{"ctx":"test","msg":"ok"}');
  assert.ok(encrypted && encrypted.includes('.'), 'Expected IV.ciphertext AES-GCM output');
  assert.equal(encrypted.includes('"ctx":"test"'), false);
});

test('Upload Security: Magic Bytes detects JPEG/PNG/WebP and rejects spoofed/SVG/>5MB files', async () => {
  const jpegBytes = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0, 0, 0, 0, 0]);
  const pngBytes = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0]);
  const webpBytes = new Uint8Array([
    0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50,
  ]);
  const fakeExeAsJpg = new Uint8Array([0x4d, 0x5a, 0x90, 0x00, 0x03, 0, 0, 0, 0, 0, 0, 0]);
  const svgBytes = new TextEncoder().encode('<svg onload=alert(1)></svg>');

  assert.equal(detectImageMimeFromMagicBytes(jpegBytes), 'image/jpeg');
  assert.equal(detectImageMimeFromMagicBytes(pngBytes), 'image/png');
  assert.equal(detectImageMimeFromMagicBytes(webpBytes), 'image/webp');
  assert.equal(detectImageMimeFromMagicBytes(fakeExeAsJpg), null);
  assert.equal(detectImageMimeFromMagicBytes(svgBytes), null);

  const validPngFile = new File([pngBytes], 'foto.png', { type: 'image/png' });
  const spoofedFile = new File([fakeExeAsJpg], 'palsu.jpg', { type: 'image/jpeg' });
  const svgFile = new File([svgBytes], 'xss.svg', { type: 'image/svg+xml' });
  const oversizedFile = new File([new Uint8Array(MAX_IMAGE_UPLOAD_BYTES + 1)], 'besar.jpg', {
    type: 'image/jpeg',
  });

  assert.equal((await validateImageUploadFile(validPngFile)).valid, true);
  assert.equal((await validateImageUploadFile(spoofedFile)).valid, false);
  assert.equal((await validateImageUploadFile(svgFile)).valid, false);
  assert.equal((await validateImageUploadFile(oversizedFile)).valid, false);
});
