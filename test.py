import re
from playwright.sync_api import Playwright, sync_playwright, expect # type: ignore


def popup_input(page, title: str, message: str) -> str:
    """ブラウザ内にポップアップのインプットボックスを表示し、入力値を返す"""
    page.evaluate(
        """({ title, message }) => {
            const overlay = document.createElement('div');
            overlay.id = 'py-popup-overlay';
            overlay.style.cssText = `
                position: fixed; top: 0; left: 0; width: 100%; height: 100%;
                background: rgba(0,0,0,0.5); z-index: 999999;
                display: flex; align-items: center; justify-content: center;
            `;
            overlay.innerHTML = `
                <div style="background:#fff; padding:24px; border-radius:8px; min-width:320px;
                            max-width:480px; font-family:sans-serif; box-shadow:0 4px 16px rgba(0,0,0,0.3);">
                    <h3 style="margin:0 0 12px 0;">${title}</h3>
                    <pre style="white-space:pre-wrap; margin:0 0 12px 0; font-family:sans-serif;">${message}</pre>
                    <input id="py-popup-input" type="text" style="width:100%; box-sizing:border-box;
                           padding:8px; font-size:14px;" />
                    <div style="margin-top:12px; text-align:right;">
                        <button id="py-popup-submit" style="padding:6px 16px;">OK</button>
                    </div>
                </div>
            `;
            document.body.appendChild(overlay);
            const input = overlay.querySelector('#py-popup-input');
            const submit = overlay.querySelector('#py-popup-submit');
            input.focus();
            const doSubmit = () => {
                overlay.setAttribute('data-value', input.value);
                overlay.setAttribute('data-submitted', 'true');
            };
            submit.addEventListener('click', doSubmit);
            input.addEventListener('keydown', (e) => {
                if (e.key === 'Enter') doSubmit();
            });
        }""",
        {"title": title, "message": message},
    )

    page.wait_for_function(
        "document.querySelector('#py-popup-overlay')?.getAttribute('data-submitted') === 'true'"
    )
    value = page.eval_on_selector(
        "#py-popup-overlay", "el => el.getAttribute('data-value')"
    )
    page.evaluate("document.getElementById('py-popup-overlay')?.remove()")
    return value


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

    meetings_message = "\n".join(f"{i + 1}: {name}" for i, name in enumerate(meetings))
    error_message = ""

    while True:
        value = popup_input(
            page, "開催情報を選択してください",
            (error_message + meetings_message) if error_message else meetings_message,
        )
        try:
            selected = int(value) - 1
            if 0 <= selected < len(meetings):
                break
        except ValueError:
            pass
        error_message = "有効な番号を入力してください\n\n"

    print(f"選択: {meetings[selected]}")
    meeting_links.nth(selected).click()
    page.wait_for_load_state()

    error_message = ""
    while True:
        value = popup_input(
            page, "レース番号を入力してください",
            error_message + "1〜12の数字を入力してください",
        )
        try:
            selected = int(value)
            if 1 <= selected <= 12:
                break
        except ValueError:
            pass
        error_message = "有効なレース番号を入力してください（1〜12）\n\n"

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
