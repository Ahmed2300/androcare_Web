import os, sys
sys.stdout.reconfigure(encoding='utf-8')

target = 'تعذر الانضمام'
for root, dirs, files in os.walk('.'):
    if '.git' in root or 'build' in root or '.dart_tool' in root:
        continue
    for f in files:
        if f.endswith('.dart') or f.endswith('.js') or f.endswith('.json') or f.endswith('.arb'):
            p = os.path.join(root, f)
            with open(p, 'r', encoding='utf-8', errors='ignore') as fp:
                for idx, line in enumerate(fp):
                    if target in line or 'ربما انتهت' in line:
                        print(f"{p}:{idx+1}: {line.strip()}")
