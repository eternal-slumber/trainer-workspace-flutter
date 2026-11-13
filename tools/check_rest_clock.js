'use strict';
const assert = require('node:assert/strict');
const { formatTime, remainingMilliseconds } = require('../android/app/src/main/assets/lab8/app.js');
assert.equal(formatTime(new Date(2026, 10, 13, 8, 3, 5)), '08:03:05');
assert.equal(remainingMilliseconds({ remaining: 30000, deadline: 40000 }, 15000), 25000);
assert.equal(remainingMilliseconds({ remaining: 12000, deadline: null }, 999999), 12000);
assert.equal(remainingMilliseconds({ remaining: 30000, deadline: 40000 }, 50000), 0);
assert.equal(remainingMilliseconds({ remaining: 30000, deadline: 40000 }, 0), 30000);
process.stdout.write('Clock and rest timer checks passed.\n');
