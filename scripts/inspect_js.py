import re

with open('build/web/main.dart.js', 'r', encoding='utf-8') as f:
    content = f.read()

# Search for places where A.a (or the getter that calls akR("")) is assigned
# At line 4364: a(){throw A.j9(A.akR(""),new Error())}
# So in class prototypes, a property getter will be `a` or `a: A.a` or something similar.
matches = re.findall(r'(\w+)\.prototype\s*=\s*\{[^}]*:\s*A\.a\b', content)
print('Prototype matches:', matches[:20])

# Also search for assignments like `a: A.a`
matches2 = re.findall(r'(\w+):\s*A\.a\b', content)
print('Key matches:', matches2[:20])
