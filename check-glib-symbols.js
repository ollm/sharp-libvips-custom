#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const {execFileSync} = require('node:child_process');

const manifestPath = path.join(__dirname, 'glib-symbols.json');
const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
const wrappers = new Map(manifest.wrappers.map((entry) => [entry.symbol, entry]));
const ignored = new Map(manifest.ignored.map((entry) => [entry.symbol, entry.reason]));
const allowedReferences = new Set([
  ...manifest.wrappers.flatMap((entry) => [entry.symbol, entry.wrapper, ...entry.sourceReferences]),
  ...ignored.keys(),
]);

function checkInventory() {
  const header = fs.readFileSync(path.join(__dirname, 'extra', 'glib_wrapper.h'), 'utf8');
  const implementation = fs.readFileSync(path.join(__dirname, 'extra', 'glib_wrapper.c'), 'utf8');
  for (const entry of manifest.wrappers) {
    if (!header.includes(entry.wrapper) || !implementation.includes(entry.wrapper) || !implementation.includes(entry.symbol)) {
      throw new Error(`Wrapper inventory entry is not implemented in extra/glib_wrapper.[ch]: ${entry.symbol}`);
    }
  }
}

function argument(name) {
  const index = process.argv.indexOf(name);
  return index < 0 ? undefined : process.argv[index + 1];
}

function walk(directory, predicate) {
  const files = [];
  for (const entry of fs.readdirSync(directory, {withFileTypes: true})) {
    const fullPath = path.join(directory, entry.name);
    if (entry.isDirectory()) {
      files.push(...walk(fullPath, predicate));
    } else if (entry.isFile() && predicate(fullPath)) {
      files.push(fullPath);
    }
  }
  return files;
}

function stripCommentsAndStrings(source) {
  let output = '';
  let state = 'code';
  for (let index = 0; index < source.length; index += 1) {
    const current = source[index];
    const next = source[index + 1];
    if (state === 'code') {
      if (current === '/' && next === '/') {
        state = 'line';
        output += '  ';
        index += 1;
      } else if (current === '/' && next === '*') {
        state = 'block';
        output += '  ';
        index += 1;
      } else if (current === '"') {
        state = 'double';
        output += ' ';
      } else if (current === '\'') {
        state = 'single';
        output += ' ';
      } else {
        output += current;
      }
    } else if (state === 'line') {
      if (current === '\n') {
        state = 'code';
        output += '\n';
      } else {
        output += ' ';
      }
    } else if (state === 'block') {
      if (current === '*' && next === '/') {
        state = 'code';
        output += '  ';
        index += 1;
      } else {
        output += current === '\n' ? '\n' : ' ';
      }
    } else {
      if (current === '\\') {
        output += '  ';
        index += 1;
      } else if ((state === 'double' && current === '"') || (state === 'single' && current === '\'')) {
        state = 'code';
        output += ' ';
      } else {
        output += current === '\n' ? '\n' : ' ';
      }
    }
  }
  return output;
}

function sourceReferences(files) {
  const references = new Map();
  const wrapperNames = manifest.wrappers
    .map((entry) => entry.wrapper.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'))
    .join('|');
  const expression = new RegExp(`\\b(?:g_[A-Za-z0-9_]+|${wrapperNames})\\s*\\(`, 'g');
  for (const file of files) {
    const source = stripCommentsAndStrings(fs.readFileSync(file, 'utf8'));
    for (const match of source.matchAll(expression)) {
      const name = match[0].replace(/\s*\($/, '');
      const names = references.get(name) || new Set();
      names.add(file);
      references.set(name, names);
    }
  }
  return references;
}

function checkReferences(files, label) {
  if (files.length === 0) {
    throw new Error(`No relevant source files found for ${label}`);
  }
  const references = sourceReferences(files);
  const unknown = [...references.keys()].filter((name) => !allowedReferences.has(name));
  if (unknown.length > 0) {
    const details = unknown.map((name) => {
      const locations = [...references.get(name)].map((file) => path.relative(process.cwd(), file)).join(', ');
      return `  ${name}: ${locations}`;
    });
    throw new Error(`Uninventoried GLib/GObject references in ${label}:\n${details.join('\n')}`);
  }
  console.log(`Audited ${references.size} GLib/GObject references in ${files.length} ${label} files.`);
}

function readNmSymbols(binary, args) {
  const output = execFileSync('nm', args.concat(binary), {encoding: 'utf8'});
  return output.split(/\r?\n/).flatMap((line) => {
    const match = line.trim().match(/(?:^|\s)([A-Za-z])\s+([A-Za-z_][A-Za-z0-9_]*)(?:@.*)?$/);
    return match ? [{type: match[1], name: match[2]}] : [];
  });
}

function checkAddon(binary) {
  const undefinedSymbols = readNmSymbols(binary, ['-D', '--undefined-only']);
  const wrapperNames = new Set(manifest.wrappers.map((entry) => entry.wrapper));
  const glibSymbols = undefinedSymbols
    .map(({name}) => name.replace(/^_/, ''))
    .filter((name) => name.startsWith('g_') || wrapperNames.has(name));
  const invalid = glibSymbols.filter((name) => !wrapperNames.has(name));
  if (invalid.length > 0) {
    throw new Error(`Addon has unwrapped GLib/GObject undefined symbols: ${[...new Set(invalid)].join(', ')}`);
  }

  const expectedWrappers = manifest.wrappers
    .filter((entry) => entry.addonReferenceRequired !== false)
    .map((entry) => entry.wrapper);
  const missing = expectedWrappers.filter((wrapper) => !glibSymbols.includes(wrapper));
  if (missing.length > 0) {
    throw new Error(`Addon does not reference the expected private-GLib wrappers: ${missing.join(', ')}`);
  }
  console.log(`Verified ${expectedWrappers.length} private-GLib wrapper references in ${binary}.`);
}

function main() {
  checkInventory();
  const sharpRoot = argument('--sharp-root');
  const vipsRoot = argument('--vips-root');
  const addon = argument('--sharp-addon');
  const sourceFiles = [];

  if (sharpRoot) {
    sourceFiles.push(...walk(path.join(sharpRoot, 'src'), (file) => /\.(?:cc|h|hpp)$/.test(file)));
  }
  if (vipsRoot) {
    const sourceCppHeaders = path.join(vipsRoot, 'cplusplus', 'include', 'vips');
    const sourceCHeaders = path.join(vipsRoot, 'libvips', 'include', 'vips');
    if (fs.existsSync(sourceCppHeaders)) {
      sourceFiles.push(...walk(sourceCppHeaders, (file) => /\.(?:cc|h|hpp)$/.test(file) || path.basename(file) === 'vips8'));
    }
    if (fs.existsSync(sourceCHeaders)) {
      sourceFiles.push(...walk(sourceCHeaders, (file) => /\.(?:cc|h|hpp)$/.test(file)));
    }
    if (!fs.existsSync(sourceCppHeaders) && !fs.existsSync(sourceCHeaders)) {
      const includeRoot = path.join(vipsRoot, 'include', 'vips');
      sourceFiles.push(...walk(includeRoot, (file) => /\.(?:cc|h|hpp)$/.test(file)));
    }
  }
  if (sourceFiles.length > 0) {
    checkReferences(sourceFiles, 'Sharp/libvips source');
  }
  if (addon) {
    checkAddon(addon);
  }
  if (sourceFiles.length === 0 && !addon) {
    throw new Error('Provide --sharp-root, --vips-root, or --sharp-addon.');
  }
}

try {
  main();
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
