# Build a Todo API with Luxid

This tutorial builds a small JSON API one piece at a time. You will create an app, add authentication, store todos in a database, protect each user's records, and exercise the API with HTTP requests.

The tutorial uses SQLite so you can start without configuring a database server. Luxid also supports PostgreSQL and MySQL; models and schema-builder migrations can work with any of the three databases.

## What you will build

| Method | Path | Purpose |
| --- | --- | --- |
| `POST` | `/tokens` | Sign in and receive a bearer token |
| `GET` | `/todos` | List your todos |
| `POST` | `/todos` | Create a todo |
| `GET` | `/todos/:id` | Read one todo |
| `PATCH` | `/todos/:id` | Change its title or completion state |
| `DELETE` | `/todos/:id` | Delete it |

Every todo belongs to the signed-in user. A user's token cannot read, change, or delete another user's todo.

## 1. Create the application

Run `luxid new` from the directory where you keep projects. Replace `/path/to/luxid` with the path to your Luxid checkout.

```sh
/path/to/luxid/bin/luxid new todo-api
cd todo-api
```
