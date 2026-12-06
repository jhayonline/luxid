# Luxid architecture

Luxid is a Lua backend framework that runs on LuaJIT and OpenResty. This document describes the implementation in this repository at version `0.1.0-dev.1`. It focuses on the code that exists today; planned features such as HTML views and browser sessions are not implemented here.

## 1. Design at a glance

Luxid combines a small request runtime with application-owned controllers, models, and migrations:
