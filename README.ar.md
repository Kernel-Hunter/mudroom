[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | **العربية**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/mudroom-banner-dark.png">
  <img alt="Mudroom: run coding agents in a sandbox and review their changes before they touch your project" src="docs/assets/mudroom-banner-light.png">
</picture>

<p align="center">
  <a href="https://kernel-hunter.github.io/mudroom/">الموقع</a> ·
  <a href="README.md">التوثيق الكامل (بالإنجليزية)</a> ·
  <a href="https://github.com/Kernel-Hunter/mudroom/releases">الإصدارات</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/Kernel-Hunter/mudroom?color=17647d"></a>
  <a href="https://github.com/Kernel-Hunter/mudroom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Kernel-Hunter/mudroom?color=17647d"></a>
</p>

> ترجمة مختصرة. ملف [README.md](README.md) الإنجليزي هو النسخة الكاملة والمرجعية.

يشغّل **Mudroom** وكلاء البرمجة مثل Claude Code وCodex وGemini CLI وopencode وAider (أو أي أمر) على نسخة مستنسخة من مشروعك داخل آلة افتراضية مصغّرة تعمل بنظام Linux، مع حصر الوصول إلى الشبكة في المضيفين الذين تسمح بهم. وعندما ينتهي الوكيل تراجع تغييراته كما تراجع pull request: تطبّق كل شيء، أو بعض الملفات، أو بعض الـ hunks، أو لا شيء، ويمكنك التراجع عن أي تطبيق لاحقًا. هو بديل محلي ومجاني لبيئات العزل السحابية للوكلاء، ولا يُركَّب مجلدك الحقيقي أبدًا.

https://github.com/user-attachments/assets/ff599cbc-fbd9-4c8f-801d-fd2e52ccb0c6

<p align="center"><sub>33 ثانية مع الصوت: يعدّل الوكيل نسخة مستنسخة داخل آلة افتراضية، ولا يصل إلا إلى المضيفين الذين تسمح بهم، وأنت تطبّق ما تختاره.</sub></p>

> **الحالة:** نموذج أولي مبكر. توقّع بعض الخشونة وتغييرات تكسر التوافق.

## جرّبه في 30 ثانية

```sh
brew install --cask kernel-hunter/tap/mudroom   # Mac, Apple silicon
mudroom setup                                   # once: VM runtime, agent image, sign-in
mudroom run ~/code/myapp -- claude              # the agent works on a clone, in a VM
mudroom review last                             # pick files or hunks, press x to apply
```

لا يُمَسّ مشروعك حتى تطبّق، والأمر `mudroom undo last` يعيده كما كان. طرق التثبيت على Linux وWindows وغيرها في قسم «التثبيت» أدناه.

## التثبيت

يعمل تطبيق Mac وواجهة CLI على أجهزة Mac بمعالج Apple silicon ونظام macOS 26 أو أحدث. أما على Linux وWindows وأجهزة Mac بمعالج Intel فيكون Mudroom واجهة CLI تستخدم Docker أو Podman.

### macOS

باستخدام Homebrew، الذي يثبّت أيضًا واجهة `container` CLI من Apple:

```sh
brew install --cask kernel-hunter/tap/mudroom
```

أو باستخدام سكربت التثبيت:

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh
```

يتطلب السكربت macOS 26 أو أحدث على Apple silicon. ينزّل أحدث إصدار، ويتحقق من SHA-256 إن نشره الإصدار، ويضع Mudroom.app في /Applications (أو في ~/Applications إذا تعذّرت الكتابة في /Applications)، وينشئ رابطًا للأمر `mudroom` في /opt/homebrew/bin أو /usr/local/bin أو ~/.local/bin. لا يستخدم sudo. اضبط `MUDROOM_VERSION=0.1.1` لاختيار إصدار. لإزالة Mudroom (تبقى جلساتك وإعداداتك):

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh -s -- --uninstall
```

تطبيق Mudroom موقَّع توقيعًا ad-hoc وغير موثَّق (not notarized). يزيل سكربت التثبيت وcask الخاص بـ Homebrew علامة الحجر، فيفتحه macOS. إذا نزّلت ملف zip من المتصفح فاستخدم إعدادات النظام > الخصوصية والأمان > فتح على أي حال، أو نفّذ `xattr -dr com.apple.quarantine /Applications/Mudroom.app`.

على جهاز Mac بمعالج Intel تعمل واجهة CLI مع Docker أو Podman؛ [ابنِها من المصدر](README.md#build-from-source).

### Windows

واجهة CLI فقط، على Windows 10/11 بمعماريتي x86_64 وarm64. باستخدام [Scoop](https://scoop.sh):

```powershell
scoop bucket add kernel-hunter https://github.com/Kernel-Hunter/scoop-bucket
scoop install mudroom
```

ثم ثبّت بيئة تشغيل للحاويات: إما [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) مع واجهة WSL 2 الخلفية (حاويات Linux، وهي الافتراضية)، أو [Podman](https://podman.io/docs/installation#windows) مع Podman machine (نفّذ `podman machine init` ثم `podman machine start`). ابنِ صورة الوكيل مرة واحدة وافحص الشبكة:

```powershell
mudroom image build --backend docker      # or --backend podman
mudroom network check --backend docker
```

شغّل `mudroom` من Windows Terminal أو أي طرفية تدعم VT. للتثبيت دون Scoop (ملف zip من الإصدار) ولمعرفة ما يختلف عن macOS وLinux، راجع [Install on Windows](README.md#install-on-windows) و[Windows](README.md#windows-1) في README الإنجليزي.

### Linux

واجهة CLI فقط، بمعماريتي x86_64 وarm64، وتُبنى من المصدر. تحتاج إلى Swift 6.2 أو أحدث ([swift.org/install](https://www.swift.org/install/)) وإلى Docker Engine أو Podman.

```sh
git clone https://github.com/Kernel-Hunter/mudroom
cd mudroom
swift build -c release
cp .build/release/mudroom /usr/local/bin/   # or anywhere on your PATH
mudroom image build --backend docker        # or --backend podman, once
mudroom network check --backend docker      # see what the sandbox can reach
```

## البدء السريع

في التطبيق:

1. افتح Mudroom وأكمل نافذة الإعداد: ثبّت بيئة تشغيل الآلة الافتراضية وشغّلها، وابنِ صورة الوكيل (بضع دقائق، مرة واحدة)، وسجّل الدخول إلى وكيل.
2. انقر New Session، واختر مجلدًا ووكيلًا، ثم ابدأ.
3. عندما ينتهي الوكيل، راجع الـ diff في Mudroom وطبّق ما تريد.

من الطرفية. على Linux وWindows تستخدم الأوامر نفسها Docker، أو Podman عند غياب Docker؛ ويمكنك الاختيار بـ `--backend`.

```sh
# Once: start the VM runtime, build the agent image, sign in an agent
mudroom setup

# Run an agent on a clone of your project
mudroom run ~/code/myapp -- claude --dangerously-skip-permissions

# Read the diff, pick files or hunks, press x to apply
mudroom review last

# See what the agent connected to, and what was blocked
mudroom network log last

# Changed your mind
mudroom undo last
```

## الميزات

تعمل وكلاء البرمجة بأفضل صورة حين تُعطَّل طلبات الأذونات، وهذا يعني أنها تستطيع حذف الملفات أو الوصول إلى أي مضيف وأنت لا تنظر. يضع Mudroom بيئة عزل وخطوة مراجعة بين الوكيل ومشروعك.

- **يبقى مجلدك كما هو.** يعدّل الوكيل نسخة مستنسخة بالنسخ عند الكتابة (copy-on-write) (على APFS، أو reflink على btrfs وXFS)، تشمل الملفات غير المتتبَّعة والمتجاهَلة، دون ملفات `.env` والمفاتيح. ولا يُركَّب مشروعك أبدًا.
- **آلة افتراضية لكل جلسة.** يشغّل `container` من Apple آلة Linux افتراضية خفيفة لكل جلسة. ويعمل Docker وPodman أيضًا، مع gVisor أو Kata إن كانا لديك.
- **قائمة سماح للشبكة.** مغلقة افتراضيًا: لا DNS ولا مسار للخروج. المخرج الوحيد وكيل (proxy) على جهازك يمرّر مضيفي API الخاصين بالوكيل مع من تضيفهم.
- **سجل لكل اتصال.** في الوضع المغلق: المضيف والمنفذ والبايتات، ومسموح أو محجوب، وأي برنامج داخل بيئة العزل فتحه (`git-remote-https` أو `node` أو `python3`).
- **تبقى المفاتيح خارج البيئة.** تُستبعد من نسخة الوكيل افتراضيًا ملفات `.env` و`*.pem` ومفاتيح SSH وملف `.netrc`. عدّل القائمة لكل مشروع أو باستخدام ملف `.mudroomignore`.
- **مراجعة كما في pull request.** ملفات مجمّعة حسب نوع التغيير، وdiff موحّد أو جنبًا إلى جنب، ومربع اختيار لكل ملف ولكل hunk. تُعلَّم تعديلاتك الخاصة منذ البداية ولا تُستبدل أبدًا.
- **التراجع واللقطات.** يمكن التراجع عن أي تطبيق بخطوة واحدة، حتى لو أُوقف في منتصفه. تُلتقط لقطات كل 5 دقائق وتُظهر ما تغيّر بعد أي نقطة.
- **أي وكيل، بتسجيل دخولك أنت.** خمسة وكلاء مُعدّون مسبقًا، أو أي أمر. سجّل الدخول بحساب Claude، أو بتسجيلات الدخول إلى ChatGPT وGoogle التي لديك أصلًا، أو بمفاتيح API، أو بنماذج محلية.

## المقارنة مع الطرق الأخرى

كيف تختلف الطرق المعتادة لتشغيل وكيل، في إعدادها الافتراضي:

| | متى تصل التعديلات إلى مجلدك | الشبكة |
|---|---|---|
| وكيل على جهازك | فورًا | كل ما يصل إليه جهازك |
| Dev container | فورًا | مفتوحة افتراضيًا |
| بيئة عزل سحابية | عندما تسحبها | تعتمد على المزوّد |
| **Mudroom** | **عندما تطبّقها** | **قائمة سماح، وكل اتصال مسجَّل** |

يمنحك الـ dev container سلسلة أدوات قابلة للتكرار، وتشغّل بيئة العزل السحابية كثيرًا من الوكلاء بالتوازي دون استخدام جهازك. لا يفعل Mudroom أيًّا من الأمرين: فهو يعمل على حاسوبك، وتطبيق المراجعة يحتاج إلى Mac بنظام macOS 26، وصورة الوكيل صورة عامة واحدة ما لم تمرّر صورتك بالخيار `--image`.

### بيئات عزل أخرى للوكلاء

جرى التحقق منها بمقارنتها بتوثيق كل مشروع في 2026-09-30. التصحيحات مرحَّب بها.

- **Mudroom.** آلة Linux افتراضية مصغّرة على نسخة مستنسخة من APFS؛ ولا يُركَّب مجلدك أبدًا. تصل كتابات الوكيل إلى مجلدك عندما تطبّقها، بعد مراجعة الـ diff لكل ملف ولكل hunk، مع إمكانية التراجع.
- **[Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/).** آلة microVM، يُركَّب مجلدك فيها للقراءة والكتابة افتراضيًا، أو نسخة git خاصة مع `--clone`. تصل الكتابات إلى مجلدك فورًا افتراضيًا؛ ومع `--clone` عندما تنفّذ fetch. تتم المراجعة عبر git في وضع النسخ.
- **[مثال `sandboxy` من Apple](https://github.com/apple/containerization/tree/main/examples/sandboxy).** آلة Linux افتراضية يُشارَك مجلدك فيها. تصل الكتابات فورًا، دون خطوة مراجعة.
- **[ArcBox](https://github.com/arcboxlabs/arcbox/blob/master/docs/agent-sandbox.md).** آلة microVM لا يُركَّب فيها شيء. لا يصل إلى مجلدك إلا ما تنسخه إلى الخارج، دون خطوة مراجعة.
- **[Claude Code sandboxing](https://code.claude.com/docs/en/sandboxing).** مجلدك الحقيقي، مع قيود على مستوى نظام التشغيل (دون آلة افتراضية). تصل الكتابات فورًا، مع طلب تأكيد لكل تعديل ما لم تتجاوز الأذونات.

إذا كان مشروعك مستودع git وكنت راضيًا بالمراجعة عبر git، فإن وضع `--clone` في Docker Sandboxes قريب من المطلوب. ويغطي Mudroom أيضًا الملفات غير المتتبَّعة والمتجاهَلة والمجلدات التي ليست مستودعات، ويوفّر شاشة مراجعة وتراجعًا لكل تطبيق.

## كيف يعمل

```mermaid
flowchart TD
    P["Your project"] -->|"copy-on-write clone"| W["Session copy"]
    W -->|"mounted at /workspace"| A
    subgraph VM["Linux micro-VM or container"]
        A["Coding agent"]
    end
    A -->|"only way out"| X["Allowlist proxy"]
    X -->|"allowed hosts"| N(("Internet"))
    W --> R["Diff review"]
    R -->|"apply what you pick"| P
    R -.->|"undo"| P
```

1. يستنسخ Mudroom المشروع مرتين: `base/` هو نقطة البداية، و`work/` هو ما يعدّله الوكيل. على APFS لا تشغل النسختان مساحة إضافية على القرص إلى أن تتغيّر الملفات.
2. يعمل الوكيل في آلة افتراضية (أو حاوية) خاصة به ولا يوجد داخلها إلا `work/`. وفي الوضع المغلق يكون الوكيل (proxy) مخرجه الوحيد، فيفحص كل مضيف مقابل قائمة سماح المشروع ويسجّل الاتصال.
3. تقارن `base/` بـ `work/` في التطبيق أو الطرفية وتطبّق ما تختاره. يتحقق Mudroom من أن كل ملف في مشروعك ما زال مطابقًا لـ `base/`، فلا تُستبدل تعديلاتك أبدًا. ويمكن التراجع عن أي تطبيق.

للمزيد راجع [Under the hood](README.md#under-the-hood) و[Network](README.md#network) و[Review and apply](README.md#review-and-apply) في README الإنجليزي.

## المتطلبات

- **macOS 26+ على Apple silicon:** التطبيق وواجهة CLI. الواجهة الخلفية للعزل `apple` (أداة `container` من Apple، آلة افتراضية لكل جلسة)، أو `docker`/`podman`.
- **macOS 26+ على Intel:** واجهة CLI فقط (تُبنى من المصدر)، مع `docker` أو `podman`.
- **Linux بمعماريتي x86_64 وarm64:** واجهة CLI فقط (تُبنى من المصدر)، مع `docker` أو `podman`.
- **Windows 10/11 بمعماريتي x86_64 وarm64:** واجهة CLI فقط ([ملف zip من الإصدار](README.md#install-on-windows) أو البناء من المصدر)، مع `docker` (Docker Desktop) أو `podman` (Podman machine).

تحتاج الواجهة الخلفية `apple` إلى واجهة [`container`](https://github.com/apple/container) CLI من Apple بالإصدار 1.5 أو أحدث. يثبّتها setup بواسطة Homebrew إن لم تكن لديك.

تختار واجهة CLI الواجهة الخلفية بالخيار `--backend apple|docker|podman|auto` (أو بالمتغير `MUDROOM_BACKEND`). القيمة الافتراضية `auto` تستخدم `container` من Apple على جهاز Mac بمعالج Apple silicon ونظام macOS 26+ إن كانت مثبّتة، وإلا Docker، وإلا Podman. تتذكر الجلسة واجهتها الخلفية، فيستخدم `mudroom start` الواجهة نفسها مجددًا. للاطلاع على اختلاف العزل عن الواجهة الخلفية القائمة على الآلة الافتراضية، راجع [Docker and Podman](README.md#docker-and-podman) في README الإنجليزي.

## القيود

- **مع الواجهة الخلفية apple تُحجب خدمات جهاز Mac نفسه بواسطة جدار حماية داخل الآلة الافتراضية، لا بواسطة الشبكة.** في الوضعين المغلق وغير المتصل لا تصل الآلة الافتراضية إلا إلى منفذ الوكيل (proxy) على جهاز Mac (راجع [The firewall in the VM](README.md#the-firewall-in-the-vm) في README الإنجليزي)، ويختبر `network check` ذلك. القواعد موجودة في نواة الآلة الافتراضية ولا يستطيع الوكيل تغييرها، لكن أي شيء على جهازك يستطيع تشغيل `container exec` (أي عملية تعمل باسمك) يمكنه الحصول على صدفة root داخل الآلة الافتراضية وإزالتها، كما يمكنه إيقاف الآلة الافتراضية. ويبقى الوكيل نفسه قابلًا للوصول، ومن خلال `host.mudroom.internal` يتصل بـ Ollama وLM Studio على جهاز Mac عند تفعيل النماذج المحلية. في الوضع المفتوح لا يُصفّى شيء، فتصل الآلة الافتراضية إلى الخدمات التي تستمع على جميع واجهات جهاز Mac. مع Docker ليس للشبكة الداخلية عنوان على المضيف، فلا شيء يُصفّى، لكن حدود الحاويات أضعف على Linux. وقد يكون لشبكة Podman عنوان؛ ويُظهر `network check` ما إذا كان المضيف قابلًا للوصول.
- **أثناء تشغيل الجلسة تكون رموزها (tokens) ومفاتيحها على القرص بنص صريح.** يحتفظ `container` من Apple ببيئة الجلسة في ملف `config.json` بصلاحيات 0644، ويعرضها Docker في `docker inspect`. راجع [How secrets reach the sandbox](README.md#how-secrets-reach-the-sandbox) في README الإنجليزي.
- تطابق قائمة الاستبعاد الأسماء لا المحتوى. الرابط الصلب إلى `.env` باسم آخر، أو مفتاح ملصَق في `config.yml`، يُنسخ. أما الملفات خارج المشروع التي يشير إليها رابط رمزي فلا تُنسخ في الحالتين، لأن الروابط لا تُتَّبع أبدًا.
- تعمل قائمة السماح بأسماء المضيفين. المضيف المسموح به مسموح به بالكامل: لا ينظر Mudroom داخل TLS، فلا يعرف أي استدعاءات API يجريها الوكيل ولا ما يرفعه.
- الأدوات التي تتجاهل متغيرات الوكيل (proxy) تفشل في الوضع المغلق. هذا مقصود، لكن بعض برامج التثبيت (وكل ما يفتح مقابس خام) سيحتاج إلى تحويل المشروع إلى الوضع المفتوح لتلك العملية.
- يُنقل تسجيل الدخول الذي يجري داخل جلسة إلى مجلد إعدادات الوكيل المشترك وتستخدمه الجلسات اللاحقة. أما كل ما عدا ذلك مما تغيّره الجلسة في نسختها (الإعدادات وhooks وخوادم MCP) فيُتجاهل.
- تتخطى اللقطات الأشجار غير المتغيّرة بمقارنة الحجم والوضع (mode) وmtime. التعديل الذي يُبقي الحجم وmtime كما هما لا يُنشئ لقطة بمفرده. أما diff المراجعة فيقارن المحتوى دائمًا.
- لا يوجد تطبيق مراجعة على Linux وWindows. `mudroom review` شاشة طرفية للملفات والـ diffs والـ hunks المفردة؛ و`mudroom hunks` و`apply --hunks` هما الطريقة القابلة للبرمجة بالسكربتات لتطبيق الـ hunks.
- على Windows لا تحمل الملفات بتّات صلاحيات يمكن مراجعتها، وتسجيل الدخول إلى Claude عبر واجهة `claude` CLI على المضيف غير متاح بعد، والنسخ المستنسخة نسخ كاملة ما لم يكن المشروع على ReFS. راجع [Windows](README.md#windows-1) في README الإنجليزي.
- التطبيق موقَّع توقيعًا ad-hoc وغير موثَّق (not notarized). راجع «التثبيت» أعلاه لمعرفة ما يعنيه ذلك عند تنزيله.

## المساهمة

تقارير الأخطاء وتصحيحات جداول المقارنة وطلبات الدمج (pull requests) مرحَّب بها. افتح [issue](https://github.com/Kernel-Hunter/mudroom/issues) للإبلاغ عن خطأ أو لاقتراح فكرة. أما الشيفرة فيعمل `swift build` و`swift test` دون آلة افتراضية على macOS وLinux وWindows (راجع [Development](README.md#development) في README الإنجليزي)، ويختبر `mudroom network check` العزل على بيئة عزل حقيقية.

إذا أفادك Mudroom فإن نجمة تساعد الآخرين على العثور عليه.

الترجمات مرحَّب بها، وكذلك تصحيحات الناطقين الأصليين عبر pull request. ملف README الإنجليزي هو المصدر.

## الرخصة

MIT. راجع [LICENSE](LICENSE).

من تطوير [Karim Masmoudi](https://github.com/Kernel-Hunter). مشاريعي الأخرى على [karimmasmoudi.vercel.app](https://karimmasmoudi.vercel.app/projects/).
