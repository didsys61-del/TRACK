const http = require('node:http');
const httpProxy = require('http-proxy');

const upstream = process.env.SUPABASE_URL;
if (!upstream || !/^https:\/\//i.test(upstream)) {
  throw new Error('SUPABASE_URL must be set to the HTTPS Supabase project URL');
}

const proxy = httpProxy.createProxyServer({
  target: upstream,
  changeOrigin: true,
  secure: true,
  ws: true,
  xfwd: true,
});

proxy.on('error', (err, req, res) => {
  console.error('Upstream proxy error:', err.message);
  if (res && !res.headersSent) {
    res.writeHead(502, { 'content-type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify({ error: 'Upstream service temporarily unavailable' }));
  } else if (res && typeof res.destroy === 'function') {
    res.destroy();
  }
});

const server = http.createServer((req, res) => {
  if (req.url === '/health' || req.url === '/healthz') {
    res.writeHead(200, { 'content-type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify({ status: 'ok', service: 'TRACK HTTPS gateway' }));
    return;
  }
  proxy.web(req, res);
});

server.on('upgrade', (req, socket, head) => {
  proxy.ws(req, socket, head);
});

const port = Number(process.env.PORT || 3000);
server.listen(port, '0.0.0.0', () => {
  console.log('TRACK HTTPS gateway listening on port', port);
});
