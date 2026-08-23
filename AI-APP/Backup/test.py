import re
from playwright.sync_api import Playwright, sync_playwright, expect # type: ignore 

def run(playwright: Playwright) -> None:
    browser = playwright.chromium.launch(headless=False)
    context = browser.new_context()
    page = context.new_page()
    page.goto("https://www.jra.go.jp/")
    page.locator("#quick_menu").get_by_role("link", name="オッズ").click()

    # 「2回新潟7日」のような開催情報リンクを取得して選択させる
    meeting_links = page.get_by_role("link", name=re.compile(r"^\d+回.+\d+日$"))
    meeting_links.first.wait_for(state="visible")
    meetings = meeting_links.all_inner_texts()

    print("開催情報を選択してください")
    for i, name in enumerate(meetings):
        print(f"{i + 1}: {name}")

    while True:
        try:
            selected = int(input("番号を入力してください: ")) - 1
            if 0 <= selected < len(meetings):
                break
        except ValueError:
            pass
        print("有効な番号を入力してください")

    print(f"選択: {meetings[selected]}")
    meeting_links.nth(selected).click()

    while True:
        try:
            selected = int(input("レース番号を入力してください: "))
            if 1 <= selected and selected <= 12:
                break
            print("有効なレース番号を入力してください（1〜12）")
        except ValueError:
            pass
            print("有効な番号を入力してください")

    page.get_by_role("link", name= str(selected) + "レース").click()
    page.get_by_role("link", name="人気順").click()

    # 対象のテーブル（または特定のクラス）を取得
    table = page.locator('table.basic.narrow-xy.tanpuku')
    # 行(tr)ごとに要素を取得
    rows = table.locator('tr').all_inner_texts()
    print("単勝オッズ")
    for text in rows:
        print(text)
    # ---------------------

    page.get_by_role("link", name="3連単").click()
    page.get_by_role("link", name="人気順").click()

    # 対象のテーブル（または特定のクラス）を取得
    table = page.locator('table.basic.narrow-xy.tan3.pop')
    # 行(tr)ごとに要素を取得
    rows = table.locator('tr').all_inner_texts()
    print("3連単オッズ")
    print(rows[0])
    print(rows[1])
    print(rows[2])
    print(rows[3])
    # ---------------------

    context.close()
    browser.close()


with sync_playwright() as playwright:
    run(playwright)
