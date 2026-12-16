/**
 * 条目正文的 HTML/CSS 模板。
 * 采用与原生界面一致的设计令牌：同一套色板、同一档字号与行高。
 */
import { WpApi } from '../model/WpApi';

export class WpHtmlBuilder {
  /** 标题/描述只做文本转义，不再让维基的内联标记漏进原生界面 */
  private static esc(text: string): string {
    let out: string = text.replace(/<[^>]*>/g, '');
    out = out.replace(/&nbsp;/g, ' ')
      .replace(/&amp;/g, '&')
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&quot;/g, '"')
      .replace(/&#39;/g, '\'');
    return out
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  private static fixUrls(html: string): string {
    let out: string = html;
    out = out.replace(/src="\/\//g, 'src="https://');
    out = out.replace(/srcset="\/\//g, 'srcset="https://');
    out = out.replace(/, \/\//g, ', https://');
    out = out.replace(/href="\/\//g, 'href="https://');
    const base: string = WpApi.overrideBase;
    if (base.length > 0) {
      out = out.replace(/https:\/\/upload\.wikimedia\.org/g, base + '/img/upload.wikimedia.org');
      out = out.replace(/https:\/\/thumb\.wikimedia\.org/g, base + '/img/thumb.wikimedia.org');
    }
    return out;
  }

  static article(lang: string, displayTitle: string, description: string, body: string,
    theme: string, fontPx: number, showImages: boolean, dimImages: boolean = false): string {
    let bg: string = '#FFFFFF';
    let fg: string = '#202122';
    let link: string = '#3366CC';
    let muted: string = '#54595D';
    let border: string = '#E6EAF0';
    let surface: string = '#F8F9FA';
    let newLink: string = '#B32424';
    if (theme === 'sepia') {
      bg = '#F8F1E0';
      fg = '#24211B';
      link = '#2F5FA8';
      muted = '#6B6250';
      border = '#E3D8C2';
      surface = '#F0E6D2';
      newLink = '#9C3B2E';
    } else if (theme === 'dark') {
      bg = '#101418';
      fg = '#EAECF0';
      link = '#7BA6F5';
      muted = '#A2A9B1';
      border = '#262D35';
      surface = '#161B22';
      newLink = '#F19A9A';
    } else if (theme === 'black') {
      bg = '#000000';
      fg = '#E8E8E8';
      link = '#8CB4FA';
      muted = '#9A9A9A';
      border = '#1F1F1F';
      surface = '#0C0C0C';
      newLink = '#F19A9A';
    }
    const imgDisplay: string = showImages ? 'block' : 'none';
    // 表格/信息框压平：维基默认的浅蓝表头、彩色底纹会顶穿原生界面，这里统一成中性卡片色
    const flatCss: string = `
  table, tr, th, td, caption, .infobox, .wikitable, .infobox-title {
    background: transparent !important; background-image: none !important;
  }
  table.infobox { background: var(--surface) !important; }
  table.wikitable th { background: var(--surface) !important; }
  th, td { color: var(--fg) !important; border-color: var(--border) !important; }
  th a, td a { color: var(--link) !important; }
  table.infobox th { color: var(--muted) !important; font-weight: 500 !important; }
  table.infobox tr + tr { border-top: 1px solid var(--border); }
  table.infobox .infobox-header, table.infobox .infobox-above, table.infobox .infobox-title {
    background: transparent !important; color: var(--fg) !important; font-weight: 600 !important;
  }
  ${dimImages && (theme === 'dark' || theme === 'black') ? 'img { filter: brightness(0.62) !important; }' :
    ((theme === 'dark' || theme === 'black') ? 'img { filter: none !important; }' : '')}`;

    return `<!DOCTYPE html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
<style>
  :root {
    --bg: ${bg};
    --fg: ${fg};
    --link: ${link};
    --muted: ${muted};
    --border: ${border};
    --surface: ${surface};
  }
  * { box-sizing: border-box; }
  html, body { margin: 0; padding: 0; background: var(--bg); color: var(--fg); }
  body {
    font-family: "HarmonyOS Sans SC", "HarmonyOS Sans", -apple-system, "PingFang SC", sans-serif;
    font-size: ${fontPx}px;
    line-height: 1.78;
    padding: 12px 20px 28px 20px;
    -webkit-text-size-adjust: 100%;
    text-rendering: optimizeLegibility;
    overflow-x: hidden;
  }
  header.wp-head { padding: 4px 0 14px 0; border-bottom: 1px solid var(--border); margin-bottom: 18px; }
  h1.wp-title {
    font-size: ${Math.round(fontPx * 1.72)}px;
    line-height: 1.24;
    font-weight: 700;
    margin: 0 0 6px 0;
    letter-spacing: -0.2px;
  }
  .wp-desc { margin: 0; color: var(--muted); font-size: ${Math.round(fontPx * 0.86)}px; line-height: 1.5; }
  h2, h3, h4, h5, h6 {
    font-weight: 600;
    line-height: 1.35;
    margin: 1.6em 0 0.55em 0;
    padding-bottom: 0.28em;
    border-bottom: 1px solid var(--border);
    scroll-margin-top: 12px;
  }
  h2 { font-size: ${Math.round(fontPx * 1.34)}px; }
  h3 { font-size: ${Math.round(fontPx * 1.14)}px; border-bottom: none; }
  h4, h5, h6 { font-size: ${Math.round(fontPx * 1.0)}px; border-bottom: none; color: var(--muted); }
  p { margin: 0 0 0.92em 0; }
  a { color: var(--link); text-decoration: none; }
  a:active { opacity: 0.6; }
  a.new { color: ${newLink}; }
  b, strong { font-weight: 600; }
  ul, ol { padding-left: 1.35em; margin: 0 0 0.95em 0; }
  li { margin-bottom: 0.32em; }
  blockquote {
    margin: 1em 0; padding: 0.55em 0.9em;
    border-left: 3px solid var(--border); color: var(--muted);
    background: var(--surface); border-radius: 0 8px 8px 0;
  }
  img { max-width: 100% !important; height: auto !important; border-radius: 8px; display: ${imgDisplay}; }
  figure, .thumb, .thumbinner, .gallerybox, .floatright, .floatleft, .tright, .tleft {
    max-width: 100% !important;
  }
  .thumb, figure[typeof~="mw:File/Thumb"], figure[typeof~="mw:File/Frame"] {
    margin: 0.9em 0 !important;
    background: transparent !important;
    border: none !important;
    width: auto !important;
    float: none !important;
  }
  .thumbinner { width: auto !important; padding: 0 !important; border: none !important; background: transparent !important; }
  .thumbcaption {
    font-size: ${Math.round(fontPx * 0.78)}px; color: var(--muted);
    line-height: 1.5; padding: 6px 2px 0 2px;
  }
  .magnify { display: none !important; }
  .gallery { display: flex; flex-wrap: wrap; gap: 8px; }
  .gallerybox { width: 46% !important; }
  table { max-width: 100% !important; border-collapse: collapse; font-size: ${Math.round(fontPx * 0.88)}px; }
  .mw-parser-output > table, table.wikitable {
    display: block; overflow-x: auto; -webkit-overflow-scrolling: touch;
    margin: 1em 0; border: 1px solid var(--border); border-radius: 10px;
  }
  table.wikitable th, table.wikitable td { padding: 8px 10px; border: 1px solid var(--border); }
  table.wikitable th { background: var(--surface); font-weight: 600; }
  table.infobox {
    display: block; overflow-x: auto;
    margin: 0.6em 0 1.2em 0; padding: 12px;
    background: var(--surface); border: 1px solid var(--border);
    border-radius: 14px; font-size: ${Math.round(fontPx * 0.84)}px; width: 100% !important;
  }
  table.infobox th, table.infobox td { padding: 5px 6px; vertical-align: top; }
  table.infobox th { text-align: left; color: var(--muted); font-weight: 500; width: 34%; }
  .infobox-title, .infobox caption { font-size: ${Math.round(fontPx * 1.0)}px; font-weight: 600; text-align: center; padding-bottom: 8px; }
  sup.reference { font-size: 0.72em; }
  .references, .reflist { font-size: ${Math.round(fontPx * 0.78)}px; line-height: 1.62; color: var(--muted); }
  .references li { margin-bottom: 0.5em; }
  .mw-editsection, .navbox, .vertical-navbox, .navbox-styles, .sistersitebox, .metadata.plainlinks,
  .ambox, .mbox-small, .noprint, .mw-jump-link, .mw-indicators, .printfooter, .catlinks,
  .mw-references-columns > .mw-references-wrap::after, .shortdescription, .hatnote.navigation-not-searchable,
  .mw-empty-elt, .mw-hidden-catlinks, .toc, #toc, .side-box, .portal, .authority-control,
  .mw-kartographer-maplink, .mw-cite-backlink { display: none !important; }
  .hatnote, .dablink { color: var(--muted); font-style: italic; font-size: ${Math.round(fontPx * 0.84)}px; }
  .quotebox, .mbox { background: var(--surface); border-radius: 12px; padding: 10px 12px; }
  hr { border: none; border-top: 1px solid var(--border); margin: 1.4em 0; }
  pre, code, tt { font-family: "HarmonyOS Sans Mono", monospace; font-size: ${Math.round(fontPx * 0.82)}px; }
  pre { overflow-x: auto; background: var(--surface); padding: 10px; border-radius: 10px; }
  .wp-end { margin-top: 2.2em; padding-top: 1em; border-top: 1px solid var(--border);
    color: var(--muted); font-size: ${Math.round(fontPx * 0.78)}px; text-align: center; }
  ${flatCss}
</style>
</head>
<body>
<header class="wp-head">
  <h1 class="wp-title">${WpHtmlBuilder.esc(displayTitle)}</h1>
  ${description.length > 0 ? '<p class="wp-desc">' + WpHtmlBuilder.esc(description) + '</p>' : ''}
</header>
<div class="mw-parser-output">${WpHtmlBuilder.fixUrls(body)}</div>
<div class="wp-end">内容来自维基百科，遵循 CC BY-SA 4.0 许可协议</div>
<script>
(function () {
  function closestAnchor(node) {
    while (node && node !== document.body) {
      if (node.tagName === 'A') { return node; }
      node = node.parentElement;
    }
    return null;
  }
  document.addEventListener('click', function (ev) {
    var a = closestAnchor(ev.target);
    if (!a) { return; }
    var href = a.getAttribute('href') || '';
    // 引用脚注：不跳转，交给原生弹参考卡片
    var inRef = false;
    var node = a;
    while (node && node !== document.body) {
      if (node.tagName === 'SUP' && (node.className || '').indexOf('reference') >= 0) { inRef = true; break; }
      node = node.parentElement;
    }
    if (inRef && href.indexOf('#') === 0) {
      ev.preventDefault();
      var cid = href.substring(1);
      var li = document.getElementById(cid);
      var txt = li ? (li.innerText || '').replace(/\\s+/g, ' ').trim() : '';
      if (window.wpBridge && window.wpBridge.openRef) { window.wpBridge.openRef(cid, txt); }
      return;
    }
    if (href.indexOf('#') === 0) { return; }
    ev.preventDefault();
    if (href.indexOf('/wiki/') === 0) {
      var t = decodeURIComponent(href.substring(6).split('#')[0]);
      t = t.replace(/_/g, ' ');
      if (window.wpBridge && window.wpBridge.openArticle) { window.wpBridge.openArticle(t); }
    } else if (href.indexOf('http') === 0) {
      if (window.wpBridge && window.wpBridge.openExternal) { window.wpBridge.openExternal(href); }
    }
  }, true);
  document.addEventListener('click', function (ev) {
    if (ev.target && ev.target.tagName === 'IMG') {
      var src = ev.target.getAttribute('src') || '';
      if (src && window.wpBridge && window.wpBridge.openImage) { window.wpBridge.openImage(src); }
    }
  }, false);
  var lastY = -1;
  var scrollPending = false;
  window.addEventListener('scroll', function () {
    if (scrollPending) { return; }
    scrollPending = true;
    requestAnimationFrame(function () {
      scrollPending = false;
      var y = window.scrollY || document.documentElement.scrollTop || 0;
      if (Math.abs(y - lastY) < 6) { return; }
      lastY = y;
      if (window.wpBridge && window.wpBridge.notifyScroll) { window.wpBridge.notifyScroll(y); }
    });
  }, { passive: true });
})();
</script>
</body>
</html>`;
  }
}
