# Luxid

Luxid is a planned batteries-included MVC web framework written in Lua. Its ambition is to be one of the fastest backend frameworks while making everyday applications easy to learn, build, and ship.

Luxid takes inspiration from Laravel’s integrated approach to application development. Controllers, views, an Active Record ORM, migrations, authentication, authorization, and validation should work together out of the box. Each common task should have one documented way to do it. A developer or coding agent who understands one feature should be able to find and change the next one by following the same conventions.

## Controllers and routes

Each controller owns its endpoints. Inspired by Axum’s composable routers, a controller exports a `route()` function that returns its routes. The application mounts the returned router under a prefix. Opening the controller shows which URLs it handles and what runs for each one.

This sketch shows a complete issues controller using Luxid’s proposed API.
