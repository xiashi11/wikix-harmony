const net = require('net');
const s = net.connect(7897, '127.0.0.1');
let buf = Buffer.alloc(0);
s.setTimeout(8000, () => { console.log('timeout'); s.destroy(); });
s.on('connect', () => {
  console.log('tcp connected');
  s.write('CONNECT zh.wikipedia.org:443 HTTP/1.1\r\nHost: zh.wikipedia.org:443\r\nProxy-Connection: Keep-Alive\r\n\r\n');
});
s.on('data', (d) => {
  buf = Buffer.concat([buf, d]);
  const i = buf.indexOf('\r\n\r\n');
  if (i >= 0) {
    console.log('HEAD:', JSON.stringify(buf.slice(0, i).toString()));
    s.destroy();
  }
});
s.on('error', (e) => console.log('error', e.message));
s.on('close', () => console.log('closed'));
