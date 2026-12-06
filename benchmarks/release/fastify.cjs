const fastify = require('fastify')({ logger: false, bodyLimit: 65536 })
const { Pool } = require('pg')
const pool = new Pool({ max: 10, connectionTimeoutMillis: 5000 })

async function query(sql, params) {
  if (pool.waitingCount >= 20) throw new Error('database pool backlog full')
  return (await pool.query(sql, params)).rows
}

fastify.get('/issues/:id', async (request, reply) => {
  if (request.params.id === '1') return { id: 1, title: 'First issue' }
  return reply.code(404).send({ error: 'Issue not found' })
})

fastify.post('/issues', async (request, reply) => {
  const match = /^Bearer +([0-9a-f]{64})$/i.exec(request.headers.authorization || '')
  const [user] = match ? await query(`SELECT u.id,u.name FROM users u JOIN luxid_api_tokens t ON t.user_id=u.id
    WHERE t.digest=sha256(convert_to($1,'UTF8')) AND t.expires_at > $2`, [match[1], Math.floor(Date.now()/1000)]) : []
  if (!user) return reply.code(401).send({ error: 'Authentication required' })
  const title = request.body?.title
  if (typeof title !== 'string' || !title.trim() || title.includes('\0') || [...title].length > 200)
    return reply.code(422).send({ error: 'Validation failed' })
  const [row] = await query('INSERT INTO issues (author_id,title) VALUES ($1,$2) RETURNING author_id,description,id,status,title', [user.id,title])
  return reply.code(201).send({ id: row.id, title: row.title, status: row.status })
})

fastify.listen({ host: '127.0.0.1', port: Number(process.env.LUXID_TEST_PORT) }).catch(err => {
  console.error(err)
  process.exit(1)
})
