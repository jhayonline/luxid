rocks=${HOME:-}/.luarocks
export LUA_PATH="./src/?.lua;./?.lua;$rocks/share/lua/5.1/?.lua;$rocks/share/lua/5.1/?/init.lua;${LUA_PATH:-;;}"
export LUA_CPATH="$rocks/lib/lua/5.1/?.so;/opt/homebrew/opt/openresty/lualib/?.so;/usr/local/opt/openresty/lualib/?.so;${LUA_CPATH:-;;}"
