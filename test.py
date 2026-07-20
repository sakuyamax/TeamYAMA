import re
from playwright.sync_api import Playwright, sync_playwright, expect


def run(playwright: Playwright) -> None:
    browser = playwright.chromium.launch(headless=False)
    context = browser.new_context()
    page = context.new_page()
    page.goto("https://www.jra.go.jp/")
    page.get_by_role("link", name="オッズ").click()
    page.get_by_role("link", name="回福島8日").click()
    page.get_by_role("link", name="1レース").click()
    page.get_by_role("link", name="人気順").click()

    # 対象のテーブル（または特定のクラス）を取得
    table = page.locator('table.basic.narrow-xy.tanpuku')
    # 行(tr)ごとに要素を取得
    rows = table.locator('tr').all_inner_texts()
    print("単勝オッズ")
    print(rows[0]) 
    print(rows[1]) 
    print(rows[2]) 
    print(rows[3]) 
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
