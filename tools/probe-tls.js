const net = require('net');
const tls = require('tls');
const https = require('https');

const s = net.connect(7897, '127.0.0.1');
let buf = Buffer.alloc(0);
let started = false;
s.on('connect', () => {
  s.write('CONNECT zh.wikipedia.org:443 HTTP/1.1\r\nHost: zh.wikipedia.org:443\r\nProxy-Connection: Keep-Alive\r\n\r\n');
});
s.on('data', function onData(d) {
  buf = Buffer.concat([buf, d]);
  const i = buf.indexOf('\r\n\r\n');
  if (i < 0 || started) {
    return;
  }
  started = true;
  s.removeListener('data', onData);
  const head = buf.slice(0, i).toString();
  const rest = buf.slice(i + 4);
  console.log('CONNECT:', head.split('\r\n')[0], 'rest bytes:', rest.length);
  if (rest.length > 0) {
    s.unshift(rest);
  }
  const t = tls.connect({ socket: s, servername: 'zh.wikipedia.org' });
  t.setTimeout(12000, () => { console.log('tls timeout'); t.destroy(); });
  t.on('secureConnect', () => {
    console.log('tls ok, authorized=', t.authorized, 'proto=', t.getProtocol());
    const options = {
      host: 'zh.wikipedia.org',
      path: '/api/rest_v1/page/summary/%E4%B8%AD%E5%9B%BD',
      headers: { 'User-Agent': 'test/1.0', 'Accept-Encoding': 'identity', 'Connection': 'close' },
      agent: false,
      createConnection: () => t
    };
    https.get(options, (res) => {
      console.log('status', res.statusCode);
      let body = '';
      res.setEncoding('utf8');
      res.on('data', (c) => body += c);
      res.on('end', () => console.log('body head:', body.substring(0, 120)));
    }).on('error', (e) => console.log('req error', e.message));
  });
  t.on('error', (e) => console.log('tls error', e.message));
});
s.on('error', (e) => console.log('sock error', e.message));
