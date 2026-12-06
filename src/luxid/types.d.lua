---@meta _

---@class Luxid.Response
---@field status integer
---@field body? any
---@field is_array? boolean
---@field is_page? boolean
---@field download_name? string
---@field allow? string
---@field challenge? string
---@field headers? table<string, string>

---@alias Luxid.Handler fun(context: Luxid.Context): Luxid.Response?

---@class Luxid.User
---@field id integer
---@field name string

---@class Luxid.Upload
---@field filename string
---@field content_type string
---@field data string
---@field size integer

---@class Luxid.Request
---@field authorization? string
---@field client_ip? string
---@field query? table<string, string|string[]>
---@field origin? string
---@field cors_method? string
---@field cors_headers? string
---@field json_null? any
---@field read_query? function
---@field read_json? function
---@field read_uploads? function

---@class Luxid.Record
---@field id? integer
---@field update fun(self: Luxid.Record, values: table): Luxid.Record
---@field delete fun(self: Luxid.Record): boolean

---@class Luxid.RelationOptions
---@field model? string
---@field foreign_key? string

---@class Luxid.Page<T>
---@field data T[]
---@field next_cursor? string

---@class Luxid.PageOptions
---@field after? string
---@field per_page? integer

---@class Luxid.Query<T>
---@field select fun(self: Luxid.Query<T>, ...: string): Luxid.Query<T>
---@field where fun(self: Luxid.Query<T>, name: string, ...: any): Luxid.Query<T>
---@field order_by fun(self: Luxid.Query<T>, name: string, direction?: "asc"|"desc"): Luxid.Query<T>
---@field limit fun(self: Luxid.Query<T>, maximum: integer): Luxid.Query<T>
---@field with fun(self: Luxid.Query<T>, name: string): Luxid.Query<T>
---@field paginate fun(self: Luxid.Query<T>, options?: Luxid.PageOptions): Luxid.Page<T>
---@field first fun(self: Luxid.Query<T>): T?
---@field all fun(self: Luxid.Query<T>): T[]
---@field exists fun(self: Luxid.Query<T>): boolean
---@field count fun(self: Luxid.Query<T>): integer

---@class Luxid.Model<T>: Luxid.Query<T>
---@field find fun(self: Luxid.Model<T>, id: integer|string): T?
---@field create fun(self: Luxid.Model<T>, values: table): T
---@field with_locked fun<R>(self: Luxid.Model<T>, id: integer|string, work: fun(record: T?): R): R
---@field factory fun(self: Luxid.Model<T>): Luxid.Factory<T>
---@field belongs_to fun(self: Luxid.Model<T>, relation: string, options?: Luxid.RelationOptions)
---@field has_many fun(self: Luxid.Model<T>, relation: string, options?: Luxid.RelationOptions)

---@class Luxid.Factory<T>
---@field make fun(self: Luxid.Factory<T>, overrides?: table): table
---@field create fun(self: Luxid.Factory<T>, overrides?: table): T

---@class Luxid.TestFakes
---@field mail? { sent: Luxid.MailMessage[] }
---@field jobs? { pushed: Luxid.PushedJob[] }
---@field storage? { disk: fun(self: table, disk?: table): Luxid.FakeDisk }

---@class Luxid.FakeDisk
---@field put fun(self: Luxid.FakeDisk, key: string, bytes: string): boolean
---@field get fun(self: Luxid.FakeDisk, key: string): string?, string?
---@field delete fun(self: Luxid.FakeDisk, key: string): boolean

---@class Luxid.ValidationRule
---@field type "string"|"integer"|"boolean"
---@field required? boolean
---@field nullable? boolean
---@field min? integer
---@field max? integer

---@alias Luxid.ValidationRules table<string, Luxid.ValidationRule>

---@class Luxid.ValidationOptions
---@field partial? boolean

---@class Luxid.MailMessage
---@field to string|string[]
---@field subject string
---@field text? string
---@field html? string

---@class Luxid.JobOptions
---@field queue? string
---@field attempts? integer
---@field delay? integer

---@class Luxid.PushedJob
---@field id integer
---@field name string
---@field payload table
---@field queue string
---@field attempts integer
---@field delay integer

---@class Luxid.ScheduledJob
---@field name string
---@field job string
---@field every? integer
---@field daily_at? string
---@field payload? table
---@field queue? string
---@field attempts? integer
