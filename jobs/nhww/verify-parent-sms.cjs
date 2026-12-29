const assert = require('node:assert/strict');
const { chromium } = require('playwright');

(async () => {
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
    let submissions = 0;
    await page.route('**/nhww/api/**', async route => {
      const request = route.request();
      const { pathname } = new URL(request.url());
      if (pathname === '/nhww/api/cases' && request.method() === 'POST') {
        submissions++;
        assert.equal(request.postDataJSON().code, '539481');
        return route.fulfill({ json: { ok: true, case: { id: 'NC-SYNTHETIC-001' } } });
      }
      if (request.method() !== 'GET') return route.abort();
      return route.fulfill({ json: {
        ok: true, authenticated: false, requireSubmissionPhone: true,
        smsAvailable: true, cases: [], items: []
      } });
    });
    await page.goto('https://xuanjunai.xin/nhww/parent.html?api=1#p=P02&e=public');
    const code = page.getByLabel('短信验证码');
    await page.locator('textarea').fill('云端浏览器合成验收建议');
    await page.getByLabel('手机号').fill('13800000000');
    await code.fill('539481');
    await page.locator('[data-act="family-submit"]').click();
    await page.locator('[data-submit-receipt] h2').waitFor();
    await page.getByRole('link', { name: '查看我的建议' }).click();
    await page.waitForURL(/P03/);
    assert.equal(submissions, 1);
    await page.getByText('提交建议', { exact: true }).first().click();
    await code.waitFor();
    assert.equal(await code.inputValue(), '');
    await code.fill('137642');
    await page.evaluate(() => dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true })));
    assert.equal(await code.inputValue(), '');
    console.log('PASS: success, return to form, and persisted page restore clear OTP');
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });

