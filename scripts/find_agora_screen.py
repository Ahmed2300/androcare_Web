import os, sys
sys.stdout.reconfigure(encoding='utf-8')

for root, dirs, files in os.walk('lib'):
    for f in files:
        if f.endswith('.dart'):
            p = os.path.join(root, f)
            with open(p, 'r', encoding='utf-8', errors='ignore') as fp:
                for idx, line in enumerate(fp):
                    if 'AgoraVideoCallScreen' in line:
                        print(f"{p}:{idx+1}: {line.strip()[:100]}")
