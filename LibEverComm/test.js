const fs = require('fs');
const path = require('path');
const deps = path.join(__dirname, '..', 'dev', 'tests', 'node_modules');
const parser = require(path.join(deps, 'luaparse'));
const { lua, lauxlib, lualib, to_luastring } = require(path.join(deps, 'fengari'));
const source = fs.readFileSync(path.join(__dirname, 'LibEverComm.lua'), 'utf8');
parser.parse(source, { luaVersion: '5.1' });
let state = lauxlib.luaL_newstate();
lualib.luaL_openlibs(state);
function run(text, name) {
  const status = lauxlib.luaL_loadbuffer(state, to_luastring(text), null, to_luastring('@' + name));
  if (status !== lua.LUA_OK || lua.lua_pcall(state, 0, 0, 0) !== lua.LUA_OK) {
    throw new Error(`${name}: ${lua.lua_tojsstring(state, -1)}`);
  }
}
run(fs.readFileSync(path.join(__dirname, 'test.lua'), 'utf8').replace('-- LIBRARY SOURCE', source), 'test.lua');
run('local source = [====[' + source + ']====]\n' +
  fs.readFileSync(path.join(__dirname, 'test-peers.lua'), 'utf8'), 'test-peers.lua');
if (process.argv[2]) {
  const throttleSource = fs.readFileSync(process.argv[2], 'utf8');
  state = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(state);
  run(fs.readFileSync(path.join(__dirname, 'test-ctl.lua'), 'utf8')
    .replace('-- THROTTLE SOURCE', throttleSource).replace('-- LIBRARY SOURCE', source), 'test-ctl.lua');
  console.log('ChatThrottleLib integration passed');
}
console.log('LibEverComm tests passed (Lua 5.1 syntax checked)');
