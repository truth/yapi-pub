#!/usr/bin/env node

const fs = require('fs');
const path = require('path');

function fail(message) {
  console.error(`ERROR: ${message}`);
  process.exit(1);
}

function readEnv(name, fallback) {
  const value = process.env[name];
  if (value === undefined || value === '') {
    return fallback;
  }
  return value;
}

function requireEnv(name) {
  const value = readEnv(name);
  if (!value) {
    fail(`Missing required environment variable: ${name}`);
  }
  return value;
}

function parseInteger(name, fallback) {
  const raw = readEnv(name, fallback);
  const value = Number.parseInt(raw, 10);
  if (!Number.isInteger(value) || value <= 0) {
    fail(`Environment variable ${name} must be a positive integer, received: ${raw}`);
  }
  return value;
}

const dataDir = readEnv('YAPI_DATA_DIR', '/data/yapi');
const configPath = path.join(dataDir, 'config.json');
const adminAccount = requireEnv('YAPI_ADMIN_EMAIL');
requireEnv('YAPI_ADMIN_PASSWORD');

const dbUser = readEnv('YAPI_DB_USER', '');
const dbPass = readEnv('YAPI_DB_PASS', '');

if ((dbUser && !dbPass) || (!dbUser && dbPass)) {
  fail('YAPI_DB_USER and YAPI_DB_PASS must be provided together when MongoDB authentication is enabled');
}

const connectString = readEnv('YAPI_DB_CONNECT_STRING', '');

let db;

if (connectString) {
  db = {
    connectString,
    DATABASE: readEnv('YAPI_DB_NAME', 'yapi'),
    authSource: readEnv('YAPI_DB_AUTH_SOURCE', ''),
    options: {}
  };
  if (dbUser) {
    db.user = dbUser;
    db.pass = dbPass;
  }
} else {
  db = {
    servername: requireEnv('YAPI_DB_HOST'),
    port: parseInteger('YAPI_DB_PORT', '27017'),
    DATABASE: requireEnv('YAPI_DB_NAME'),
    authSource: readEnv('YAPI_DB_AUTH_SOURCE', '')
  };
  if (dbUser) {
    db.user = dbUser;
    db.pass = dbPass;
  }
}

const config = {
  port: String(parseInteger('YAPI_PORT', '3000')),
  adminAccount,
  timeout: parseInteger('YAPI_TIMEOUT', '120000'),
  db,
  mail: {
    enable: false
  }
};

fs.mkdirSync(dataDir, { recursive: true });
fs.writeFileSync(configPath, `${JSON.stringify(config, null, 2)}\n`, 'utf8');

console.log(`INFO: Wrote runtime config to ${configPath}`);
