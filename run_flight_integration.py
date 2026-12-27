import ctypes, os
os.chdir(os.path.dirname(__file__))
lua=ctypes.CDLL('liblua5.4.so.0')
lua.luaL_newstate.restype=ctypes.c_void_p
s=lua.luaL_newstate()
lua.luaL_openlibs.argtypes=[ctypes.c_void_p]; lua.luaL_openlibs(s)
lua.luaL_loadfilex.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_char_p]
lua.lua_pcallk.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_int,ctypes.c_int,ctypes.c_longlong,ctypes.c_void_p]
lua.lua_tolstring.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p]; lua.lua_tolstring.restype=ctypes.c_char_p
code=lua.luaL_loadfilex(s,b'test_flight_integration.lua',None)
if not code: code=lua.lua_pcallk(s,0,-1,0,0,None)
if code: raise SystemExit(lua.lua_tolstring(s,-1,None).decode())
