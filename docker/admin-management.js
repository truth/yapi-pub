#!/usr/bin/env node

const path = require('path');
const mongoose = require('mongoose');

function fail(message) {
  console.error(`ERROR: ${message}`);
  process.exit(1);
}

async function closeConnection() {
  if (mongoose.connection.readyState !== 0) {
    await mongoose.connection.close();
  }
}

const yapiHome = process.env.YAPI_HOME || '/opt/yapi';
const adminAccount = process.env.YAPI_ADMIN_EMAIL;
const adminPassword = process.env.YAPI_ADMIN_PASSWORD;
const mode = process.argv[2];

if (!mode) {
  fail('Missing admin-management mode. Use one of: status, sync-password');
}

const yapi = require(path.join(yapiHome, 'server/yapi.js'));
const commons = require(path.join(yapiHome, 'server/utils/commons.js'));
const dbModule = require(path.join(yapiHome, 'server/utils/db.js'));
const userModel = require(path.join(yapiHome, 'server/models/user.js'));

yapi.commons = commons;

async function connect() {
  await dbModule.connect();
  return mongoose.connection.db.collection('user');
}

async function status() {
  if (!adminAccount) {
    fail('YAPI_ADMIN_EMAIL is required');
  }

  const userCollection = await connect();
  const existingAdmin = await userCollection.findOne({ role: 'admin' }, { projection: { email: 1 } });

  if (!existingAdmin) {
    await closeConnection();
    process.exit(0);
  }

  await closeConnection();

  if (existingAdmin.email === adminAccount) {
    process.exit(10);
  }

  console.error(`ERROR: Existing admin email is ${existingAdmin.email}, not ${adminAccount}`);
  process.exit(11);
}

async function syncPassword() {
  if (!adminAccount) {
    fail('YAPI_ADMIN_EMAIL is required');
  }
  if (!adminPassword) {
    fail('YAPI_ADMIN_PASSWORD is required');
  }

  await connect();

  const userInst = yapi.getInst(userModel);
  const user = await userInst.findByEmail(adminAccount);

  if (!user) {
    await closeConnection();
    fail(`Unable to find initialized YApi admin account: ${adminAccount}`);
  }

  const passsalt = user.passsalt || commons.randStr();
  const encryptedPassword = commons.generatePassword(adminPassword, passsalt);

  await userInst.update(user._id, {
    password: encryptedPassword,
    passsalt,
    up_time: commons.time()
  });

  await closeConnection();
  console.log(`INFO: Synced runtime admin password for ${adminAccount}`);
}

async function main() {
  try {
    if (mode === 'status') {
      await status();
      return;
    }

    if (mode === 'sync-password') {
      await syncPassword();
      return;
    }

    fail(`Unsupported admin-management mode: ${mode}`);
  } catch (error) {
    await closeConnection();
    fail(error && error.message ? error.message : String(error));
  }
}

main();
