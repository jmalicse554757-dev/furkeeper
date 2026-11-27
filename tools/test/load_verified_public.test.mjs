import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { buildLoadBatches, rowToClinic } from '../load_verified_clinics/load.mjs';

const confirmed = {
  clinic_id: '', osm_id: '', name: 'Davao City Veterinary Office', kind: 'vet',
  address: 'Davao City', landmark: '', lat: '7.0647', lng: '125.6088', phone: '(082) 000 0000',
  hours: '', open_247: 'no', species: 'dog;cat', confirmed_on: '2026-11-20',
  confirmed_by: 'call', agreed_to_list: 'public',
};

const fakeDb = {
  collection: (name) => ({
    doc: (id) => ({ id: id ?? 'auto', path: `${name}/${id ?? 'auto'}` }),
  }),
};

describe('load_verified_clinics public listings (BR-45)', () => {
  it('public with confirmation is verified and logged as public', () => {
    const clinic = rowToClinic(confirmed);
    assert.equal(clinic.data.verified, true);
    assert.equal(clinic.listing, 'public');
    assert.ok(clinic.data.lastChecked instanceof Date);
    const [[clinicWrite, logWrite]] = buildLoadBatches(fakeDb, [clinic], 'admin@example.com', new Map());
    assert.equal(clinicWrite.data.verified, true);
    assert.equal(logWrite.data.listing, 'public');
  });

  it('public without confirmation stays unverified and has no lastChecked', () => {
    const clinic = rowToClinic({ ...confirmed, confirmed_on: '', confirmed_by: '' });
    assert.equal(clinic.data.verified, false);
    assert.ok(!('lastChecked' in clinic.data));
    assert.equal(clinic.confirmedBy, null);
    const [[clinicWrite, logWrite]] = buildLoadBatches(fakeDb, [clinic], 'admin@example.com', new Map());
    assert.ok(!('lastChecked' in clinicWrite.data));
    assert.equal(logWrite.data.confirmedOn, null);
    assert.equal(logWrite.data.listing, 'public');
  });

  it('accepts public after trimming and lowercasing', () => {
    for (const value of ['Public', ' public ']) {
      const clinic = rowToClinic({ ...confirmed, agreed_to_list: value });
      assert.equal(clinic.listing, 'public');
      assert.equal(clinic.data.verified, true);
    }
  });

  it('keeps yes rows verified and logs listing as agreed', () => {
    const clinic = rowToClinic({ ...confirmed, agreed_to_list: 'yes' });
    assert.equal(clinic.data.verified, true);
    assert.ok(clinic.data.lastChecked instanceof Date);
    assert.equal(clinic.listing, 'agreed');
    const [[, logWrite]] = buildLoadBatches(fakeDb, [clinic], 'admin@example.com', new Map());
    assert.equal(logWrite.data.listing, 'agreed');
  });

  it('public with only one confirmation column filled is an error (typo guard)', () => {
    assert.match(rowToClinic({ ...confirmed, confirmed_by: '' }).error, /both/);
    assert.match(rowToClinic({ ...confirmed, confirmed_on: '' }).error, /both/);
  });

  it('skips no, empty, and unsupported public spellings with reasons', () => {
    assert.match(rowToClinic({ ...confirmed, agreed_to_list: 'no' }).skip, /not yes/);
    assert.match(rowToClinic({ ...confirmed, agreed_to_list: '' }).skip, /empty/);
    assert.match(rowToClinic({ ...confirmed, agreed_to_list: 'pub' }).skip, /not yes/);
  });
});
