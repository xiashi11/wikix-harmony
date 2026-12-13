/** 注入到 WebView 的 JS 桥：把正文里的链接点击回传到原生页面 */
export class WpWebBridge {
  onArticle: (title: string) => void = () => {
  };
  onExternal: (url: string) => void = () => {
  };
  onImage: (url: string) => void = () => {
  };
  onRef: (anchorId: string, text: string) => void = () => {
  };
  onScroll: (y: number) => void = () => {
  };

  openArticle(title: string): void {
    this.onArticle(title);
  }

  openExternal(url: string): void {
    this.onExternal(url);
  }

  openImage(url: string): void {
    this.onImage(url);
  }

  openRef(anchorId: string, text: string): void {
    this.onRef(anchorId, text);
  }

  notifyScroll(y: number): void {
    this.onScroll(y);
  }

}
