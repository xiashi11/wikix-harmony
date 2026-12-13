/**
 * Wikipedia 本地反向代理（仅开发验证用，不属于应用本体，交付时可不打包）
 *
 * 场景：模拟器本身能上网，但所在网络对 wikipedia.org 存在 DNS 污染/连接超时，
 * 而主机可以通过本地代理正常访问。此时由主机转发，应用在
 * 「设置 → 高级 → 服务端点」填入 http://<主机>:8123 即可加载真实内容。
 *
 * 路由：
 *   /{lang}/api/rest_v1/...       -> https://{lang}.wikipedia.org/api/rest_v1/...
 *   /{lang}/w/api.php?...         -> https://{lang}.wikipedia.org/w/api.php?...
 *   /img/{upstreamHost}/{path}    -> https://{upstreamHost}/{path}
 *
 * 启动：node wiki-proxy.js [listenPort] [proxyHost] [proxyPort]
 */
const http = require('http');
const net = require('net');
const tls = require('tls');

const LISTEN_PORT = parseInt(process.argv[2] || '8123', 10);
const PROXY_HOST = process.argv[3] || '127.0.0.1';
const PROXY_PORT = parseInt(process.argv[4] || '7897', 10);

function connectViaProxy(host, port, cb) {
  const socket = net.connect(PROXY_PORT, PROXY_HOST);
  let buffer = Buffer.alloc(0);
  let done = false;
  socket.setTimeout(15000, () => {
    if (!done) {
      done = true;
      socket.destroy();
      cb(new Error('proxy connect timeout'));
    }
  });
  const onData = (chunk) => {
    buffer = Buffer.concat([buffer, chunk]);
    const idx = buffer.indexOf('\r\n\r\n');
    if (idx < 0 || done) {
      return;
    }
    done = true;
    socket.removeListener('data', onData);
    const head = buffer.slice(0, idx).toString();
    const rest = buffer.slice(idx + 4);
    if (!/^HTTP\/1\.[01] 200/.test(head)) {
      socket.destroy();
      cb(new Error('proxy connect failed: ' + head.split('\r\n')[0]));
      return;
    }
    socket.setTimeout(0);
    if (rest.length > 0) {
      socket.unshift(rest);
    }
    cb(null, socket);
  };
  socket.on('data', onData);
  socket.on('error', (err) => {
    if (!done) {
      done = true;
      cb(err);
    }
  });
  socket.write(`CONNECT ${host}:${port} HTTP/1.1\r\nHost: ${host}:${port}\r\nProxy-Connection: Keep-Alive\r\n\r\n`);
}

function dechunk(body) {
  const out = [];
  let pos = 0;
  while (pos < body.length) {
    const lineEnd = body.indexOf('\r\n', pos);
    if (lineEnd < 0) {
      break;
    }
    const size = parseInt(body.slice(pos, lineEnd).toString().trim(), 16);
    if (!size || Number.isNaN(size)) {
      break;
    }
    const start = lineEnd + 2;
    out.push(body.slice(start, start + size));
    pos = start + size + 2;
  }
  return Buffer.concat(out);
}

function forward(clientReq, clientRes, upstreamHost, upstreamPath) {
  connectViaProxy(upstreamHost, 443, (err, socket) => {
    if (err) {
      clientRes.writeHead(502, { 'Content-Type': 'text/plain; charset=utf-8' });
      clientRes.end('proxy error: ' + err.message);
      return;
    }
    const acceptEncoding = clientReq.headers['accept-encoding'] || 'identity';
    const acceptLanguage = clientReq.headers['accept-language'] || 'zh-cn';
    const t = tls.connect({ socket: socket, servername: upstreamHost });
    let raw = Buffer.alloc(0);
    let finished = false;
    const fail = (msg) => {
      if (finished) {
        return;
      }
      finished = true;
      try {
        clientRes.writeHead(502, { 'Content-Type': 'text/plain; charset=utf-8' });
        clientRes.end('upstream error: ' + msg);
      } catch (ignore) {
      }
      t.destroy();
    };
    t.setTimeout(30000, () => fail('timeout'));
    t.on('error', (e) => fail(e.message));
    t.on('secureConnect', () => {
      t.write(`GET ${upstreamPath} HTTP/1.1\r\n` +
        `Host: ${upstreamHost}\r\n` +
        `User-Agent: WikipediaHarmony/1.0 (HarmonyOS; local-proxy)\r\n` +
        `Accept: */*\r\n` +
        `Accept-Language: ${acceptLanguage}\r\n` +
        `Accept-Encoding: ${acceptEncoding}\r\n` +
        `Connection: close\r\n\r\n`);
    });
    t.on('data', (chunk) => {
      raw = Buffer.concat([raw, chunk]);
    });
    t.on('end', () => {
      if (finished) {
        return;
      }
      finished = true;
      const split = raw.indexOf('\r\n\r\n');
      if (split < 0) {
        clientRes.writeHead(502, { 'Content-Type': 'text/plain' });
        clientRes.end('bad upstream response');
        return;
      }
      const headLines = raw.slice(0, split).toString().split('\r\n');
      const status = parseInt(headLines[0].split(' ')[1], 10) || 502;
      const headers = {};
      let chunked = false;
      for (let i = 1; i < headLines.length; i++) {
        const colon = headLines[i].indexOf(':');
        if (colon <= 0) {
          continue;
        }
        const key = headLines[i].slice(0, colon).trim().toLowerCase();
        const value = headLines[i].slice(colon + 1).trim();
        if (key === 'connection' || key === 'keep-alive' || key === 'transfer-encoding') {
          if (key === 'transfer-encoding' && /chunked/i.test(value)) {
            chunked = true;
          }
          continue;
        }
        headers[key] = value;
      }
      let body = raw.slice(split + 4);
      if (chunked) {
        body = dechunk(body);
      }
      console.log(`${new Date().toISOString()} -> ${status} ${body.length}B ${upstreamHost}${upstreamPath.substring(0, 60)}`);
      headers['content-length'] = String(body.length);
      headers['access-control-allow-origin'] = '*';
      clientRes.writeHead(status, headers);
      clientRes.end(body);
    });
  });
}

const server = http.createServer((req, res) => {
  const url = req.url || '/';
  const queryIdx = url.indexOf('?');
  const query = queryIdx >= 0 ? url.substring(queryIdx) : '';
  const pathOnly = queryIdx >= 0 ? url.substring(0, queryIdx) : url;
  const parts = pathOnly.split('/').filter((p) => p.length > 0);
  if (parts.length === 0) {
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('wikipedia local proxy ok');
    return;
  }
  if (parts[0] === 'img' && parts.length >= 3) {
    forward(req, res, parts[1], '/' + parts.slice(2).join('/') + query);
    return;
  }
  const lang = parts[0];
  console.log(`${new Date().toISOString()} ${req.method} ${url}`);
  if (!/^[a-z-]{2,12}$/.test(lang)) {
    res.writeHead(400, { 'Content-Type': 'text/plain' });
    res.end('bad lang');
    return;
  }
  forward(req, res, lang + '.wikipedia.org', '/' + parts.slice(1).join('/') + query);
});

server.on('clientError', (err, socket) => {
  try {
    socket.end('HTTP/1.1 400 Bad Request\r\n\r\n');
  } catch (ignore) {
  }
});

server.listen(LISTEN_PORT, '0.0.0.0', () => {
  console.log(`wiki proxy listening on :${LISTEN_PORT}, upstream ${PROXY_HOST}:${PROXY_PORT}`);
});
