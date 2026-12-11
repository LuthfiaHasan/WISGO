import test from 'node:test';
import assert from 'node:assert/strict';
import {
  canAccessAdminMenu,
  decodeJwtPayload,
  getAllowedMenusForRole,
  getDefaultMenuForRole,
  isAllowedAdminRole,
  isJwtExpired,
} from '../src/utils/rbac';

function makeMockJwt(payload: Record<string, unknown>): string {
  const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
  const body = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const sig = 'a'.repeat(43);
  return `${header}.${body}.${sig}`;
}

test('RBAC: only admin_dispar and pokdarwis are allowed admin roles', () => {
  assert.equal(isAllowedAdminRole('admin_dispar'), true);
  assert.equal(isAllowedAdminRole('pokdarwis'), true);
  assert.equal(isAllowedAdminRole('tourist'), false);
  assert.equal(isAllowedAdminRole('admin'), false);
  assert.equal(isAllowedAdminRole(''), false);
  assert.equal(isAllowedAdminRole(undefined), false);
  assert.equal(isAllowedAdminRole(null), false);
});

test('RBAC: pokdarwis restricted to destinations, cms_360, trip_go while admin_dispar gets all 6', () => {
  assert.deepEqual(getAllowedMenusForRole('pokdarwis'), [
    'destinations',
    'cms_360',
    'trip_go',
  ]);
  assert.equal(canAccessAdminMenu('pokdarwis', 'destinations'), true);
  assert.equal(canAccessAdminMenu('pokdarwis', 'cms_360'), true);
  assert.equal(canAccessAdminMenu('pokdarwis', 'trip_go'), true);
  assert.equal(canAccessAdminMenu('pokdarwis', 'challenges'), false);
  assert.equal(canAccessAdminMenu('pokdarwis', 'command_center'), false);
  assert.equal(canAccessAdminMenu('pokdarwis', 'dispar_analytics'), false);

  assert.equal(getAllowedMenusForRole('admin_dispar').length, 6);
  assert.equal(canAccessAdminMenu('admin_dispar', 'dispar_analytics'), true);
  assert.equal(canAccessAdminMenu('tourist', 'destinations'), false);
  assert.equal(getDefaultMenuForRole('pokdarwis'), 'destinations');
});

test('JWT helper: detects expired, valid, and malformed JWT tokens accurately', () => {
  const nowSec = Math.floor(Date.now() / 1000);
  const validToken = makeMockJwt({ sub: 'u-1', role: 'admin_dispar', exp: nowSec + 600 });
  const expiredToken = makeMockJwt({ sub: 'u-1', role: 'admin_dispar', exp: nowSec - 60 });
  const noExpToken = makeMockJwt({ sub: 'u-1', role: 'admin_dispar' });

  assert.equal(decodeJwtPayload(validToken)?.role, 'admin_dispar');
  assert.equal(isJwtExpired(validToken), false);
  assert.equal(isJwtExpired(expiredToken), true);
  assert.equal(isJwtExpired(noExpToken), true);
  assert.equal(isJwtExpired('not.a.valid.jwt.at.all'), true);
});
