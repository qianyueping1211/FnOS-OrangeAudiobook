import { http } from '@kit.NetworkKit';
import { APIClient } from '../core/APIClient';
import {
  DSChip,
  DSColor,
  DSIcon,
  DSPrimaryButton,
  DSRadius,
  DSSecondaryButton,
  DSSpace,
  DSSearchField,
  DSTag,
  DSTextField,
  HairlineDivider,
  OrangeSegmentedControl
} from '../core/DesignSystem';
import { CoverView } from '../components/CommonViews';
import { Book, Chapter, chapterDisplayTitle } from '../model/Models';

interface ChapterDraft {
  id: string;
  title: string;
  chapter_index: number;
  is_extra: number;
  modified: boolean;
}

interface BatchChapterItem {
  id: string;
  title: string;
  chapter_index: number;
  is_extra: number;
}

interface BatchChaptersReq {
  updates: BatchChapterItem[];
}

interface ScrapeDiffReq {
  query: string;
  author?: string;
  narrator?: string;
}

interface ScrapeMetaDTO {
  title?: string;
  author?: string;
  narrator?: string;
  description?: string;
  cover_url?: string;
  tags?: string[];
  genre?: string;
}

interface ScrapeDiffDTO {
  current: ScrapeMetaDTO;
  scraped: ScrapeMetaDTO;
}

interface ScrapeFieldVal {
  value: Object;
}

interface ScrapeApplyReq {
  fields: Record<string, ScrapeFieldVal>;
  apply_metadata: boolean;
}

/// 章节编辑弹窗（1:1 对齐飞牛网页端 PUT /api/books/:id/chapters/batch）
@Component
export struct ChapterManagerSheet {
  @Prop bookId: string = '';
  @Prop initialChapters: Chapter[] = [];
  onClose: () => void = () => {};
  onSaved: () => void = () => {};

  @State private drafts: ChapterDraft[] = [];
  @State private search: string = '';
  @State private showBatchReplace: boolean = false;
  @State private findText: string = '';
  @State private replaceText: string = '';
  @State private editingIdx: number = -1;
  @State private editTitle: string = '';
  @State private editIndexStr: string = '';
  @State private editExtra: number = 0;
  @State private saving: boolean = false;
  @State private errorText: string = '';

  aboutToAppear(): void {
    const out: ChapterDraft[] = [];
    for (let i = 0; i < this.initialChapters.length; i++) {
      const ch = this.initialChapters[i];
      out.push({
        id: ch.id,
        title: ch.title && ch.title.length > 0 ? ch.title : chapterDisplayTitle(ch, i),
        chapter_index: ch.chapter_index ?? (i + 1),
        is_extra: ch.is_extra ?? 0,
        modified: false
      });
    }
    this.drafts = out;
  }

  private modifiedCount(): number {
    let n = 0;
    for (let i = 0; i < this.drafts.length; i++) {
      if (this.drafts[i].modified) {
        n++;
      }
    }
    return n;
  }

  private visibleIndices(): number[] {
    const q = this.search.trim().toLowerCase();
    const out: number[] = [];
    for (let i = 0; i < this.drafts.length; i++) {
      if (q.length === 0 || this.drafts[i].title.toLowerCase().includes(q)) {
        out.push(i);
      }
    }
    return out;
  }

  private reindexAll(): void {
    const next: ChapterDraft[] = [];
    for (let i = 0; i < this.drafts.length; i++) {
      const d = this.drafts[i];
      const expected = i + 1;
      next.push({
        id: d.id,
        title: d.title,
        chapter_index: expected,
        is_extra: d.is_extra,
        modified: d.modified || d.chapter_index !== expected
      });
    }
    this.drafts = next;
  }

  private applyBatchReplace(): void {
    if (this.findText.length === 0) {
      return;
    }
    const next: ChapterDraft[] = [];
    for (let i = 0; i < this.drafts.length; i++) {
      const d = this.drafts[i];
      if (d.title.includes(this.findText)) {
        next.push({
          id: d.id,
          title: d.title.split(this.findText).join(this.replaceText),
          chapter_index: d.chapter_index,
          is_extra: d.is_extra,
          modified: true
        });
      } else {
        next.push(d);
      }
    }
    this.drafts = next;
  }

  private toggleExtra(idx: number): void {
    const next = this.drafts.slice();
    const d = next[idx];
    next[idx] = {
      id: d.id,
      title: d.title,
      chapter_index: d.chapter_index,
      is_extra: d.is_extra === 1 ? 0 : 1,
      modified: true
    };
    this.drafts = next;
  }

  private openSingleEdit(idx: number): void {
    const d = this.drafts[idx];
    this.editingIdx = idx;
    this.editTitle = d.title;
    this.editIndexStr = `${d.chapter_index}`;
    this.editExtra = d.is_extra;
  }

  private confirmSingleEdit(): void {
    if (this.editingIdx < 0 || this.editingIdx >= this.drafts.length) {
      return;
    }
    const next = this.drafts.slice();
    const d = next[this.editingIdx];
    const parsed = parseInt(this.editIndexStr.trim());
    next[this.editingIdx] = {
      id: d.id,
      title: this.editTitle.trim(),
      chapter_index: !isNaN(parsed) && parsed >= 0 ? parsed : d.chapter_index,
      is_extra: this.editExtra,
      modified: true
    };
    this.drafts = next;
    this.editingIdx = -1;
  }

  private async saveAll(): Promise<void> {
    const updates: BatchChapterItem[] = [];
    for (let i = 0; i < this.drafts.length; i++) {
      const d = this.drafts[i];
      if (d.modified) {
        updates.push({
          id: d.id,
          title: d.title,
          chapter_index: d.chapter_index,
          is_extra: d.is_extra
        });
      }
    }
    if (updates.length === 0) {
      return;
    }
    this.saving = true;
    this.errorText = '';
    try {
      const body: BatchChaptersReq = { updates: updates };
      await APIClient.getInstance().raw(http.RequestMethod.PUT, `/api/books/${this.bookId}/chapters/batch`, undefined, body);
      this.onSaved();
      this.onClose();
    } catch (e) {
      this.errorText = e instanceof Error ? e.message : '保存失败';
    } finally {
      this.saving = false;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Column()
          .width('100%')
          .height(64)
          .backgroundColor('#80000000')
          .onClick(() => this.onClose())

        Column({ space: 12 }) {
          Row() {
            Text('取消').fontSize(15).fontColor(DSColor.TEXT_SECONDARY).onClick(() => this.onClose())
            Text(`章节编辑 (${this.drafts.length})`)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
            Text(this.saving ? '保存中…' : '保存')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.modifiedCount() > 0 ? DSColor.ACCENT : DSColor.TEXT_SECONDARY)
              .onClick(() => {
                if (!this.saving && this.modifiedCount() > 0) {
                  this.saveAll();
                }
              })
          }
          .width('100%')

          DSSearchField({ placeholder: '筛选章节标题', text: $search })

          Row({ space: 8 }) {
            DSChip({ title: '一键重排编号', active: false, onTap: () => this.reindexAll() })
            DSChip({ title: '批量替换标题', active: this.showBatchReplace, onTap: () => { this.showBatchReplace = !this.showBatchReplace; } })
            Blank()
            if (this.modifiedCount() > 0) {
              DSTag({ title: `已改 ${this.modifiedCount()} 项` })
            }
          }
          .width('100%')

          if (this.showBatchReplace) {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Column() { DSTextField({ placeholder: '查找文本', text: $findText }) }.layoutWeight(1)
                Column() { DSTextField({ placeholder: '替换为（留空删除）', text: $replaceText }) }.layoutWeight(1)
              }
              DSSecondaryButton({ title: '应用批量替换', onTap: () => this.applyBatchReplace() })
            }
            .padding(12)
            .backgroundColor(DSColor.SURFACE)
            .borderRadius(DSRadius.CARD)
            .border({ width: 0.75, color: DSColor.STROKE })
          }

          if (this.errorText.length > 0) {
            Text(this.errorText).fontSize(12).fontColor(DSColor.DANGER).width('100%')
          }

          List() {
            ForEach(this.visibleIndices(), (idx: number) => {
              ListItem() {
                Column() {
                  Row({ space: 10 }) {
                    Text(`${this.drafts[idx].chapter_index}`)
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.drafts[idx].modified ? DSColor.ACCENT : DSColor.TEXT_SECONDARY)
                      .width(28)
                      .textAlign(TextAlign.Center)

                    Text(this.drafts[idx].title)
                      .fontSize(14)
                      .fontWeight(this.drafts[idx].modified ? FontWeight.Bold : FontWeight.Normal)
                      .fontColor(this.drafts[idx].modified ? DSColor.ACCENT : DSColor.TEXT_PRIMARY)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)

                    Text(this.drafts[idx].is_extra === 1 ? '番外' : '正文')
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.drafts[idx].is_extra === 1 ? '#FFFFFF' : DSColor.TEXT_SECONDARY)
                      .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                      .backgroundColor(this.drafts[idx].is_extra === 1 ? DSColor.ACCENT : DSColor.SURFACE)
                      .borderRadius(DSRadius.PILL)
                      .onClick(() => this.toggleExtra(idx))

                    DSIcon({ icon: $r('app.media.ic_edit'), iconSize: 14, tint: DSColor.TEXT_SECONDARY })
                  }
                  .width('100%')
                  .padding({ top: 12, bottom: 12 })
                  .onClick(() => this.openSingleEdit(idx))

                  HairlineDivider({ leading: 38 })
                }
              }
            }, (idx: number) => `ch_ed_${idx}_${this.drafts[idx].title}_${this.drafts[idx].chapter_index}_${this.drafts[idx].is_extra}`)
          }
          .layoutWeight(1)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 18, bottom: 20 })
        .backgroundColor('#16181F')
        .borderRadius({ topLeft: 24, topRight: 24 })
        .border({ width: { top: 0.75 }, color: '#22FFFFFF' })
      }
      .width('100%')
      .height('100%')

      // 单章编辑子弹窗
      if (this.editingIdx >= 0) {
        Column() {
          Column().layoutWeight(1).width('100%').backgroundColor('#80000000').onClick(() => { this.editingIdx = -1; })
          Column({ space: 14 }) {
            Row() {
              Text('取消').fontSize(15).fontColor(DSColor.TEXT_SECONDARY).onClick(() => { this.editingIdx = -1; })
              Text('编辑章节').fontSize(16).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY).layoutWeight(1).textAlign(TextAlign.Center)
              Text('   ').width(40)
            }.width('100%')

            Column({ space: 6 }) {
              Text('章节标题').fontSize(12).fontColor(DSColor.TEXT_SECONDARY)
              DSTextField({ placeholder: '章节标题', text: $editTitle })
            }.alignItems(HorizontalAlign.Start).width('100%')

            Row({ space: 10 }) {
              Column({ space: 6 }) {
                Text('章节序号').fontSize(12).fontColor(DSColor.TEXT_SECONDARY)
                DSTextField({ placeholder: '序号', text: $editIndexStr, isNumber: true })
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)

              Column({ space: 6 }) {
                Text('章节类型').fontSize(12).fontColor(DSColor.TEXT_SECONDARY)
                OrangeSegmentedControl({ titles: ['正文', '番外'], selection: $editExtra })
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }.width('100%')

            DSPrimaryButton({ title: '确定', onTap: () => this.confirmSingleEdit() })
          }
          .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 18, bottom: 32 })
          .backgroundColor('#1C1E26')
          .borderRadius({ topLeft: 24, topRight: 24 })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}

/// 在线刮削弹窗（1:1 对齐飞牛网页端 POST /api/books/:id/scrape-diff & scrape-apply）
@Component
export struct ScrapeBookSheet {
  @Prop book: Book = { id: '' };
  onClose: () => void = () => {};
  onApplied: () => void = () => {};

  @State private query: string = '';
  @State private author: string = '';
  @State private narrator: string = '';
  @State private loading: boolean = false;
  @State private applying: boolean = false;
  @State private errorText: string = '';
  @State private diff: ScrapeDiffDTO | null = null;

  @State private selCover: boolean = true;
  @State private selTitle: boolean = true;
  @State private selAuthor: boolean = true;
  @State private selNarrator: boolean = true;
  @State private selGenre: boolean = true;
  @State private selTags: boolean = true;
  @State private selDesc: boolean = true;

  aboutToAppear(): void {
    this.query = this.book.title ?? '';
    this.author = this.book.author ?? '';
    this.narrator = this.book.narrator ?? '';
  }

  private async runScrape(): Promise<void> {
    const q = this.query.trim();
    if (q.length === 0) {
      return;
    }
    this.loading = true;
    this.errorText = '';
    const req: ScrapeDiffReq = { query: q };
    if (this.author.trim().length > 0) {
      req.author = this.author.trim();
    }
    if (this.narrator.trim().length > 0) {
      req.narrator = this.narrator.trim();
    }
    try {
      this.diff = await APIClient.getInstance().post<ScrapeDiffDTO>(`/api/books/${this.book.id}/scrape-diff`, req);
    } catch (e) {
      this.errorText = e instanceof Error ? e.message : '刮削失败';
    } finally {
      this.loading = false;
    }
  }

  private async applyScrape(): Promise<void> {
    if (!this.diff) {
      return;
    }
    const s = this.diff.scraped;
    const fields: Record<string, ScrapeFieldVal> = {};
    if (this.selCover && s.cover_url && s.cover_url.length > 0) {
      fields['cover_url'] = { value: s.cover_url };
    }
    if (this.selTitle && s.title && s.title.length > 0) {
      fields['title'] = { value: s.title };
    }
    if (this.selAuthor && s.author && s.author.length > 0) {
      fields['author'] = { value: s.author };
    }
    if (this.selNarrator && s.narrator && s.narrator.length > 0) {
      fields['narrator'] = { value: s.narrator };
    }
    if (this.selGenre && s.genre && s.genre.length > 0) {
      fields['genre'] = { value: s.genre };
    }
    if (this.selTags && s.tags && s.tags.length > 0) {
      fields['tags'] = { value: s.tags };
    }
    if (this.selDesc && s.description && s.description.length > 0) {
      fields['description'] = { value: s.description };
    }

    this.applying = true;
    this.errorText = '';
    try {
      const req: ScrapeApplyReq = { fields: fields, apply_metadata: true };
      await APIClient.getInstance().raw(http.RequestMethod.POST, `/api/books/${this.book.id}/scrape-apply`, undefined, req);
      this.onApplied();
      this.onClose();
    } catch (e) {
      this.errorText = e instanceof Error ? e.message : '应用失败';
    } finally {
      this.applying = false;
    }
  }

  build() {
    Column() {
      Column()
        .width('100%')
        .height(64)
        .backgroundColor('#80000000')
        .onClick(() => this.onClose())

      Column({ space: 12 }) {
        Row() {
          Text('关闭').fontSize(15).fontColor(DSColor.TEXT_SECONDARY).onClick(() => this.onClose())
          Text('在线刮削')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(DSColor.TEXT_PRIMARY)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
          Text('   ').width(40)
        }.width('100%')

        Scroll() {
          Column({ space: 14 }) {
            // 刮削搜索表单
            Column({ space: 10 }) {
              Text('刮削关键词').fontSize(12).fontColor(DSColor.TEXT_SECONDARY).width('100%')
              DSTextField({ placeholder: '输入书名进行在线刮削', text: $query })
              Row({ space: 8 }) {
                Column() { DSTextField({ placeholder: '作者（可选）', text: $author }) }.layoutWeight(1)
                Column() { DSTextField({ placeholder: '演播者（可选）', text: $narrator }) }.layoutWeight(1)
              }.width('100%')
              DSPrimaryButton({
                title: this.loading ? '正在刮削…' : (this.diff === null ? '开始在线刮削' : '重新刮削'),
                loading: this.loading,
                isDisabled: this.query.trim().length === 0,
                onTap: () => { this.runScrape(); }
              })
            }
            .padding(14)
            .backgroundColor(DSColor.SURFACE)
            .borderRadius(DSRadius.CARD)
            .border({ width: 0.75, color: DSColor.STROKE })

            if (this.errorText.length > 0) {
              Text(this.errorText)
                .fontSize(12)
                .fontColor(DSColor.DANGER)
                .width('100%')
                .padding(10)
                .backgroundColor('#1FFF453A')
                .borderRadius(DSRadius.INPUT)
            }

            if (this.diff !== null) {
              Text('勾选需要应用的刮削字段')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(DSColor.TEXT_SECONDARY)
                .width('100%')

              if (this.diff.scraped.cover_url && this.diff.scraped.cover_url.length > 0) {
                Row({ space: 12 }) {
                  CoverView({ url: this.diff.scraped.cover_url, corner: DSRadius.COVER_SM, coverSize: 60 })
                  Column({ space: 3 }) {
                    Text('封面图片').fontSize(15).fontWeight(FontWeight.Medium).fontColor(DSColor.TEXT_PRIMARY)
                    Text('使用刮削到的新封面').fontSize(12).fontColor(DSColor.TEXT_SECONDARY)
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.selCover })
                    .selectedColor(DSColor.ACCENT)
                    .onChange((v: boolean) => { this.selCover = v; })
                }
                .padding(14)
                .backgroundColor(DSColor.SURFACE)
                .borderRadius(DSRadius.CARD)
                .border({ width: 0.75, color: DSColor.STROKE })
              }

              Column() {
                this.diffRow('书名', this.diff.current.title ?? '', this.diff.scraped.title ?? '', this.selTitle, (v: boolean) => { this.selTitle = v; })
                this.diffRow('作者', this.diff.current.author ?? '', this.diff.scraped.author ?? '', this.selAuthor, (v: boolean) => { this.selAuthor = v; })
                this.diffRow('演播者', this.diff.current.narrator ?? '', this.diff.scraped.narrator ?? '', this.selNarrator, (v: boolean) => { this.selNarrator = v; })
                this.diffRow('分类', this.diff.current.genre ?? '', this.diff.scraped.genre ?? '', this.selGenre, (v: boolean) => { this.selGenre = v; })
                this.diffRow('标签', (this.diff.current.tags ?? []).join(', '), (this.diff.scraped.tags ?? []).join(', '), this.selTags, (v: boolean) => { this.selTags = v; })
                this.diffRow('简介', this.diff.current.description ?? '', this.diff.scraped.description ?? '', this.selDesc, (v: boolean) => { this.selDesc = v; })
              }
              .backgroundColor(DSColor.SURFACE)
              .borderRadius(DSRadius.CARD)
              .border({ width: 0.75, color: DSColor.STROKE })

              DSPrimaryButton({
                title: this.applying ? '正在应用…' : '应用选中的刮削结果',
                loading: this.applying,
                onTap: () => { this.applyScrape(); }
              })
            }
          }
          .padding({ bottom: 28 })
        }
        .scrollBar(BarState.Off)
        .layoutWeight(1)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 18, bottom: 20 })
      .backgroundColor('#16181F')
      .borderRadius({ topLeft: 24, topRight: 24 })
      .border({ width: { top: 0.75 }, color: '#22FFFFFF' })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  diffRow(label: string, currentVal: string, scrapedVal: string, checked: boolean, onToggle: (v: boolean) => void) {
    if (scrapedVal.trim().length > 0) {
      Column() {
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text(label).fontSize(12).fontWeight(FontWeight.Bold).fontColor(DSColor.ACCENT)
            if (currentVal.length > 0 && currentVal !== scrapedVal) {
              Text(`原：${currentVal}`).fontSize(12).fontColor(DSColor.TEXT_SECONDARY).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            Text(scrapedVal).fontSize(14).fontColor(DSColor.TEXT_PRIMARY).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Toggle({ type: ToggleType.Switch, isOn: checked })
            .selectedColor(DSColor.ACCENT)
            .onChange((v: boolean) => onToggle(v))
        }
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })

        HairlineDivider({ leading: 14 })
      }
    }
  }
}
