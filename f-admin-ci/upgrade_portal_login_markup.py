"""Prevent native form navigation from putting login fields in a URL."""

def upgrade(source):
    form = '<form><label>邮箱<input name="email"'
    button = '<button type="submit">登录</button>'
    if source.count(form) != 1 or source.count(button) != 1:
        raise ValueError('Expected exactly one original community login form')
    # The existing session script attaches its submit handler before its
    # controls function enables the button. POST protects native submission too.
    updated = source.replace(form, '<form method="post"><label>邮箱<input name="email"', 1)
    updated = updated.replace(button, '<button type="submit" disabled>登录</button>', 1)
    compile(updated, 'community-web-login-markup.py', 'exec')
    return updated
