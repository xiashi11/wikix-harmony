/**
 * 把 Wikipedia REST parse 返回的 HTML 片段，解析成 ArkUI 可原生绘制的块模型。
 * 目的：正文不再是 Web（ArkWeb 图层采样不到，材质/模糊都盖不住），而是真正的原生节点。
 * 只有数学公式/音视频这类原生画不了的内嵌件才整篇降级回 Web。
 */

export class WpSeg {
  text: string = '';
  href: string = '';
  bold: boolean = false;
  italic: boolean = false;

  constructor(text: string) {
    this.text = text;
  }
}

export class WpBlock {
  /** h2 / h3 / h4 / p / figure / ul / ol / quote / table / infobox */
  kind: string = 'p';
  segs: WpSeg[] = [];
  items: WpSeg[][] = [];
  /** 表格：每行若干单元格 */
  rows: WpSeg[][] = [];
  src: string = '';
  caption: string = '';
  /** 二级标题的 HTML id，目录点击靠它对位 */
  anchorId: string = '';

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class WpWikiDoc {
  blocks: WpBlock[] = [];
  /** 出现公式/音视频等原生画不了的块 */
  needWeb: boolean = false;
}

const ENTITY: Record<string, string> = {
  '&amp;': '&', '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': '\'', '&apos;': '\'',
  '&nbsp;': ' ', '&mdash;': '—', '&ndash;': '–', '&hellip;': '…', '&middot;': '·', '&times;': '×',
  '&laquo;': '«', '&raquo;': '»', '&deg;': '°', '&plusmn;': '±'
};

function decode(text: string): string {
  let out: string = text;
  for (const key of Object.keys(ENTITY)) {
    out = out.split(key).join(ENTITY[key]);
  }
  out = out.replace(/&#(\d+);/g, (_m: string, d: string) => {
    const code: number = Number(d);
    return code > 0 && code < 0x110000 ? String.fromCharCode(code) : '';
  });
  out = out.replace(/&#x([0-9a-fA-F]+);/g, (_m: string, d: string) => {
    const code: number = parseInt(d, 16);
    return code > 0 && code < 0x110000 ? String.fromCharCode(code) : '';
  });
  return out;
}

function stripTags(html: string): string {
  return decode(html.replace(/<[^>]*>/g, ' ')).replace(/\s+/g, ' ').trim();
}

/** 内联片段解析：保留 <a href> / <b> / <i> */
function parseInline(html: string): WpSeg[] {
  const segs: WpSeg[] = [];
  const hrefStack: string[] = [];
  const boldStack: boolean[] = [];
  const italicStack: boolean[] = [];
  const token: RegExp = /<\/?[^>]+>|[^<]+/g;
  let m: RegExpExecArray | null = token.exec(html);
  while (m !== null) {
    const raw: string = m[0];
    if (raw.startsWith('<')) {
      const lower: string = raw.toLowerCase();
      if (lower.startsWith('<a ') || lower === '<a>') {
        const hm: RegExpMatchArray | null = raw.match(/href\s*=\s*"([^"]*)"/i);
        hrefStack.push(hm === null ? '' : decode(hm[1]));
      } else if (lower === '</a>') {
        hrefStack.pop();
      } else if (lower.startsWith('<b') || lower.startsWith('<strong')) {
        boldStack.push(true);
      } else if (lower === '</b>' || lower === '</strong>') {
        boldStack.pop();
      } else if (lower.startsWith('<i') || lower.startsWith('<em')) {
        italicStack.push(true);
      } else if (lower === '</i>' || lower === '</em>') {
        italicStack.pop();
      } else if (lower === '<br>' || lower === '<br/>' || lower === '<br />') {
        segs.push(new WpSeg('\n'));
      }
    } else {
      const text: string = decode(raw);
      if (text.length > 0) {
        const seg: WpSeg = new WpSeg(text);
        seg.href = hrefStack.length > 0 ? hrefStack[hrefStack.length - 1] : '';
        seg.bold = boldStack.length > 0;
        seg.italic = italicStack.length > 0;
        segs.push(seg);
      }
    }
    m = token.exec(html);
  }
  return merge(segs);
}

function merge(segs: WpSeg[]): WpSeg[] {
  const out: WpSeg[] = [];
  for (const s of segs) {
    if (out.length === 0) {
      out.push(s);
      continue;
    }
    const last: WpSeg = out[out.length - 1];
    if (s.text !== '\n' && last.href === s.href && last.bold === s.bold && last.italic === s.italic) {
      last.text = last.text + s.text;
    } else {
      out.push(s);
    }
  }
  while (out.length > 0 && out[0].text.trim().length === 0) {
    out.shift();
  }
  while (out.length > 0 && out[out.length - 1].text.trim().length === 0) {
    out.pop();
  }
  // 段首/段尾的空行、缩进会变成可见空白，直接剪掉
  if (out.length > 0) {
    out[0].text = out[0].text.replace(/^\s+/, '');
    out[out.length - 1].text = out[out.length - 1].text.replace(/\s+$/, '');
  }
  return out;
}

function noiseText(html: string): boolean {
  const t: string = stripTags(html);
  if (t.length === 0) {
    return true;
  }
  const names: string[] = ['参考文献', '注释', '外部链接', '参见', '延伸阅读', '参考来源', '脚注', '参考资料'];
  return names.indexOf(t) >= 0;
}

export class WpWikiDocParser {
  /** 解析出的块是否值得原生渲染 */
  static parse(html: string): WpWikiDoc {
    const doc: WpWikiDoc = new WpWikiDoc();
    let body: string = html;
    body = body.replace(/<style[\s\S]*?<\/style>/gi, '');
    body = body.replace(/<script[\s\S]*?<\/script>/gi, '');
    body = body.replace(/<sup[\s\S]*?<\/sup>/gi, '');
    body = body.replace(/<ol[^>]*class="[^"]*references[^"]*"[\s\S]*?<\/ol>/gi, '');
    if (/<math|<audio|<video|<svg/i.test(body)) {
      doc.needWeb = true;
      return doc;
    }

    const openers: string[] = ['<table', '<h2', '<h3', '<h4', '<figure', '<blockquote', '<ul', '<ol', '<p'];
    const closers: Record<string, string> = {
      '<table': '</table>', '<h2': '</h2>', '<h3': '</h3>', '<h4': '</h4>', '<figure': '</figure>',
      '<blockquote': '</blockquote>', '<ul': '</ul>', '<ol': '</ol>', '<p': '</p>'
    };
    let pos: number = 0;
    let guard: number = 0;
    while (pos < body.length && guard < 4000) {
      guard++;
      // 找最近的一个块起始
      let bestTag: string = '';
      let bestAt: number = -1;
      for (const tag of openers) {
        const at: number = body.indexOf(tag, pos);
        if (at >= 0 && (bestAt < 0 || at < bestAt)) {
          bestAt = at;
          bestTag = tag;
        }
      }
      if (bestAt < 0) {
        break;
      }
      // 跳过 <p> 里套的 <table> 之类：以实际最近的为准已经保证了顺序
      const close: string = closers[bestTag];
      const contentStart: number = body.indexOf('>', bestAt);
      if (contentStart < 0) {
        break;
      }
      const closeAt: number = body.indexOf(close, contentStart);
      if (closeAt < 0) {
        break;
      }
      const openTagText: string = body.substring(bestAt, contentStart + 1);
      const inner: string = body.substring(contentStart + 1, closeAt);
      pos = closeAt + close.length;
      if (noiseText(inner)) {
        continue;
      }
      if (bestTag === '<table') {
        const isInfobox: boolean = openTagText.toLowerCase().indexOf('infobox') >= 0;
        const block: WpBlock = new WpBlock(isInfobox ? 'infobox' : 'table');
        const rowRe: RegExp = /<tr[^>]*>([\s\S]*?)<\/tr>/gi;
        let row: RegExpExecArray | null = rowRe.exec(inner);
        while (row !== null) {
          const cells: WpSeg[] = [];
          const cellRe: RegExp = /<t[hd][^>]*>([\s\S]*?)<\/t[hd]>/gi;
          let cell: RegExpExecArray | null = cellRe.exec(row[1]);
          while (cell !== null) {
            // 单元格里的列表和换行要保留成多行：否则「地标串」「坐标 + 地址」会被拍平成一大段
            const cellHtml: string = cell[1]
              .replace(/<br\s*\/?>/gi, '\n')
              .replace(/<\/li>/gi, '\n')
              .replace(/<li[^>]*>/gi, '')
              .replace(/<\/(ul|ol|div|p)>/gi, '\n');
            const csegs: WpSeg[] = parseInline(cellHtml);
            let text: string = '';
            for (const cs of csegs) {
              text = text + cs.text;
            }
            // 信息框里的 <li> 会把项目符号带进单元格文本，表格里再显示一遍就成了「· 市委书记」
            // \u2219 \u2027 是排版用的中点/连字点，同样去掉；\u30fb（片假名中点）是人名里的真字符，不能删
            text = text.replace(/[\u00b7\u2022\u2023\u25aa\u2219\u2027\u25e6]/g, '');
            text = text.replace(/^[\s·・|]+/, '').replace(/[\s·・|]+$/, '');
            text = text.replace(/[ \t]+/g, ' ').replace(/\s*\n\s*/g, '\n').trim();
            if (text.length > 0) {
              cells.push(new WpSeg(text));
            }
            cell = cellRe.exec(row[1]);
          }
          if (cells.length > 0) {
            block.rows.push(cells);
          }
          row = rowRe.exec(inner);
        }
        if (true) {
          // 移动版信息框常把「字段名」和「值」拆成两行单格，这里合并回一行
          const merged: WpSeg[][] = [];
          let i: number = 0;
          while (i < block.rows.length) {
            const row: WpSeg[] = block.rows[i];
            if (row.length === 1 && i + 1 < block.rows.length && block.rows[i + 1].length === 1
              && row[0].text.length <= 10 && /^[0-9一二三四五六七八九十（(]/.test(block.rows[i + 1][0].text)) {
              merged.push([row[0], block.rows[i + 1][0]]);
              i += 2;
              continue;
            }
            merged.push(row);
            i++;
          }
          block.rows = merged;
        }
        if (block.rows.length > 0) {
          doc.blocks.push(block);
        }
        continue;
      }
      if (bestTag === '<figure') {
        const img: RegExpMatchArray | null = inner.match(/<img[^>]*src\s*=\s*"([^"]+)"/i);
        if (img === null) {
          continue;
        }
        const cap: RegExpMatchArray | null = inner.match(/<figcaption[^>]*>([\s\S]*?)<\/figcaption>/i);
        const block: WpBlock = new WpBlock('figure');
        const src: string = img[1];
        block.src = src.startsWith('//') ? 'https:' + src : src;
        block.caption = cap === null ? '' : stripTags(cap[1]);
        doc.blocks.push(block);
        continue;
      }
      if (bestTag === '<ul' || bestTag === '<ol') {
        const block: WpBlock = new WpBlock(bestTag === '<ul' ? 'ul' : 'ol');
        const liRe: RegExp = /<li[^>]*>([\s\S]*?)<\/li>/gi;
        let li: RegExpExecArray | null = liRe.exec(inner);
        while (li !== null) {
          const segs: WpSeg[] = parseInline(li[1]);
          if (segs.length > 0) {
            block.items.push(segs);
          }
          li = liRe.exec(inner);
        }
        if (block.items.length > 0) {
          doc.blocks.push(block);
        }
        continue;
      }
      const segs: WpSeg[] = parseInline(inner);
      if (segs.length === 0) {
        continue;
      }
      const kind: string = bestTag === '<p' ? 'p' : bestTag.replace('<', '').replace('>', '');
      const idm: RegExpMatchArray | null = openTagText.match(/id\s*=\s*"([^"]*)"/i);
      const block: WpBlock = new WpBlock(bestTag === '<blockquote' ? 'quote' : kind);
      block.segs = segs;
      block.anchorId = idm === null ? '' : idm[1];
      doc.blocks.push(block);
    }
    // 信息框通常在正文首段之前，挪到首段之后，和官方 App 的阅读顺序一致
    if (doc.blocks.length >= 2 && doc.blocks[0].kind === 'infobox' && doc.blocks[1].kind === 'p') {
      const box: WpBlock = doc.blocks[0];
      doc.blocks.splice(0, 1);
      doc.blocks.splice(1, 0, box);
    }
    return doc;
  }
}
