import os

keywords = ['late ', 'late final ']
for root, dirs, files in os.walk('lib'):
    for f in files:
        if f.endswith('.dart'):
            p = os.path.join(root, f)
            with open(p, 'r', encoding='utf-8', errors='ignore') as fp:
                for idx, line in enumerate(fp):
                    if any(k in line for k in keywords):
                        # Filter out comments
                        stripped = line.strip()
                        if not stripped.startswith('//') and not stripped.startswith('*'):
                            print(f"{p}:{idx+1}: {stripped}")
