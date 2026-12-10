# Doctor Web Auth Bounce — Fix Plan (2026-09-23)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** إيقاف ارتداد جلسة الطبيب على ويب PWA إلى شاشة الدخول بعد دخول ناجح، بمعالجة السبب الجذري المُثبَّت بالأدلة الحية.

**Architecture:** إصلاح من مستويين في نفس المسار: (1) `loginWithEmail` يقبل `userType: UserType?` بقيمة افتراضية `null` بحيث لا تُفرض شخصية "مريض" على الشاشة العامة، (2) مسارات الحرائق (guards) في `_handleLoginSuccess` تُصفّر الحالة كاملة بعد `signOut()` بدل `copyWith` الذي يحتفظ بالمستخدم القديم.

**Tech Stack:** Flutter web (release عبر `build_web.ps1`)، Firebase Auth، flutter_riverpod، mockito tests (VM).

## Global Constraints

- `lib/features/patient/consultation/**` محظور تماماً (مكالمات المرحلة 3 حية).
- لا أي تغييرات تصميمية؛ `AppColors.primary (0xFF4A90E2)` لا يُمس؛ خط Cairo إلزامي.
- قبل أي commit: مهارتا `clean-code-guard` (§15.1) و`test-guard` (§15.2) إلزاميتان.
- `dart analyze` بلا مشاكل جديدة؛ الاختبارات لا تتجاوز baseline (~183 فشلاً موروثاً — يُقارن قبل الاعتماد).
- النشر عبر `build_web.ps1` فقط (المشروع `elajtech-fc804`)؛ لا تعديل بيانات إنتاج خارج حسابي الاختبار (انظر info.txt).
- `flutter test -p chrome` معطل على هذه الآلة — التحقق الويبي عبر كروم حقيقي + CDP (سكربتات `scratch/`).

---

## 0) تقرير التشخيص (مُثبَّت بالأدلة — systematic-debugging مكتمل)

### السبب الجذري (proven)

`lib/features/auth/presentation/screens/login_screen.dart:85-91` — الشاشة العامة تستدعي:

```dart
await ref
    .read(authProvider.notifier)
    .loginWithEmail(
      _emailController.text.trim(),
      _passwordController.text,
    );
```

**بدون `userType`**، فتأخذ المعامل قيمته الافتراضية `UserType.patient` (تعريف `auth_provider.dart:243`).

النتيجة لحساب طبيب — سباق بين مسارين:

1. **مسار الفوز الظاهر:** `signIn` يُطلق `authStateChanges` → `_checkCurrentUser()` (لا يعرف `requestedType` إطلاقاً) → `isAuthenticated=true` → تظهر لوحة الطبيب.
2. **مسار القتل:** يستكمل `loginWithEmail` سلسلته (`await _saveCredentials` + أعمال FCM token) ثم ينادي `_handleLoginSuccess(user, requestedType: patient)` → **حارس عدم تطابق النوع** (`auth_provider.dart:516-539`) يكتشف `doctor != patient` → `await _authRepository.signOut()` + `isAuthenticated=false`. ولأن `copyWith` لا يستطيع تعيين `user: null` يبقى `user` القديم → البصمة `isAuthenticated=false | hasUser=true` → `AuthWrapper` يعرض `LoginScreen` = **الارتداد**.

### الأدلة الحية (إنتاج androcare360.web.app، كروم حقيقي + CDP، جولة 5 مؤرشفة `scratch/dbg_run5_console.txt`)

```
22:56:39.983  ✅ [LoginScreen] signIn success received | userType=doctor | isActive=true
22:56:52.052  🚫 [LoginScreen] patient redirect blocked reason=بيانات الدخول غير صحيحة. هذا الحساب مسجل كـ طبيب، يرجى استخدام خيار تسجيل دخول مريض.
22:56:55.699  🧭 [AuthWrapper] auth snapshot | isLoading=false | isAuthenticated=false | hasUser=true | userType=doctor | isActive=true
22:56:55.801  🧭 [AuthWrapper] navigation decision -> LoginScreen
```

- نفس الرسالة حرفياً ظهرت في snackbar أحمر بالقطة `scratch/dbg_15_doctor_t35.png`.
- رُصدت البصمة `isAuthenticated=false | hasUser=true` نفسها في الأدلة القديمة (`scratch/console_log.txt`) قبل هذا التشخيص.
- **توقيت "ثوانٍ ثم ارتداد":** الفجوة بين نجاح الدخول وإطلاق الحارس (12 ثانية في الجولة 5، ~30 ثانية في جولة 3، وأطول في جولة 1) هي زمن استكمال `loginWithEmail` بعد `signIn`: كتابة `flutter_secure_storage` (web) + جلب FCM token (مهلة 6 ثوانٍ، وApp Check enterprise المعطوب يبطئه) + تحديث `fcmToken` في Firestore (مهلة 8 ثوانٍ). تذبذب هذا الزمن يفسر تذبذب "ثوانٍ ثم ارتداد" وعندما تتأخر السلسلة كثيراً يبدو الدخول مستقراً.

### إثباتات استبعاد الفرضيات الأخرى

- **جلسة Firebase لا تسقط وحدها:** المريض صمد عبر reload بالكامل (`scratch/dbg_13_patient_reload_t45.png`) بينما الطبيب انمحت جلسته من IndexedDB (`firebase:authUser` اختفى) — الحذف سببه `signOut()` داخل الحارس، لا عطل persistence.
- **لا signOut تلقائي آخر:** grep كامل — كل `signOut/logout` إما من أزرار المستخدم أو من حرائق `_handleLoginSuccess` الثلاثة (والطبيب اجتاز حارسي الموافقة والنشاط لأن اللوحة ظهرت).
- **App Check 403 / التصميم الموحد:** الارتداد يتكرر على بناء الإنتاج القديم والحالي، والاستثناء غير المصغّر القديم (`dbg_console.txt` — `Overlay.of` في مسار الرنين) مختلف عن مشكلة الارتداد؛ مسار الرنين عولج سابقاً بـ`navigator.overlay` وهو شاذ عن هذا السبب.
- **اختبار يُقدّس الخلل:** `test/unit/providers/auth_provider_test.dart:397` ("should reject login when user type mismatch") يمرر بيانات طبيب **بدون `userType`** ويتوقع `signOut` — أي أن الاختبار رمّز سلوك الخلل بافتراض أن المستدعي يمرر النوع دائماً، والواقع أن الشاشة العامة لا تمرره أبداً (وشاشة الأدمن تمرر `UserType.admin` صراحةً في `admin_login_screen.dart:57` — ولهذا لا يرتد الأدمن).

### ملاحظات جانبية خارج نطاق هذا الإصلاح (موثقة لمهام مستقلة)

1. `[EXCEPTION] Error` عند الإقلاع (ستاك مصغّر `bml.aF4/Js.am_` في الإنتاج) — موجود حتى في جلسات المريض ولا يؤثر على الجلسة.
2. `404 /assets/sounds/incoming_call.wav` — أصل صوتي مفقود (تجميلي).
3. بطء استعادة الجلسة بعد reload (~30-45 ثانية حتى للمريض) — مسار `getCurrentUser` (مهلة شبكة ثم fallback كاش) — تحسين تحمل لاحق.

---

### 0.1) جولة مراجعة §15.3 (claude-delegate — APPROVE-WITH-FIXES) ودمجها

المراجعة الخصمية (جلسة Claude مستقلة read-only) أكدت التشخيص والاتجاه وأسدلت 8 ملاحظات، دُمجت كالتالي:

1. **[P0] خطأ ترجمة محتمل في فرع التسجيل:** `signUp(userType: userType)` يتطلب `UserType` غير فارغ. → Task 1 Step 3 أضيف له: resolve محلي `final registrationUserType = userType ?? UserType.patient;` يُمرر لـ`signUp` فقط (دلالة التسجيل تبقى patient كالسابق).
2. **[P0] `FakeInteractiveAuthNotifier` في `test/widget/screens/auth_wrapper_test.dart:57` يتصرف بتوقيع قديم → `invalid_override`. → أُضيف الملف لملفات Task 1 مع تحديث التوقيع إلى `UserType? userType`.
3. **[P0] اختبا التسجيل (300-393) يعتمدان الافتراض patient في stubs دقيقة. → يُحل تلقائياً بالـresolve في (1)؛ وأُضيف تحقق صريح في Task 3 بتشغيلهما.
4. **[P1] اختبار "stale user" كما كان مكتوباً لن يحمر لأن `state.user` يبقى null قبل الحارس. → عُدّل: يُبذر المستخدم عبر stub `getCurrentUser() → Right(doctorUser)` فيبني نفس سباق الإنتاج (constructor `_checkCurrentUser` يزرع user قبل الحارس) — أحمر حقيقي قبل الإصلاح.
5. **[P1] التغطية شملت حارساً واحداً من ثلاثة. → أُضيفا نسختان مبذورتان لحارسي الموافقة المعلقة والحساب المعطل.
6. **[P2] التصفير الكامل يمسح `verificationId` حقول OTP الهاتفية لو أطلق حارس أثناء دخول هاتفي — مقصود وصحيح (credential مستهلك أصلاً، ومطابق لنمط `logout()` الحالي `state = AuthState()`). توثيقاً لا تغييراً.
7. **[P2] نطاق "لا مستدعين متأثرين" حُصر بـlib/ — المستدعون في test/ غطتهم (2) و(3).
8. **[P2] خطوات E2E (Task 4) تحققت المراجعة كاملة (build_web.ps1 موجود، elajtech-fc804 في .firebaserc) — بلا ملاحظات.

**تعديل تنفيذي بعد الحراس (§15.1):** لتفادي `avoid_redundant_argument_values` الجديدة، (أ) تمرير `userType: null` الصريح في login_screen استُبدل بتعليق العقد + الاعتماد على اختبار الانحدار كحارس (تغيير الافتراضي مستقبلاً يُحمرّه)، و(ب) تصفير الحرائق صار `AuthState(error: ...)` بلا معاملات مطابقة للافتراض. dart analyze على الملفات المتغيرة: 2 infos موروثتان فقط (baseline).

### Task 1: السماح بالدخول العام دون فرض نوع (إصلاح الجذر)

**Files:**
- Modify: `lib/features/auth/providers/auth_provider.dart:238-252` (توقيع `loginWithEmail`) و`~262` (resolve نوع التسجيل)
- Modify: `lib/features/auth/presentation/screens/login_screen.dart:84-91` (تمرير صريح `userType: null` مع تعليق القيد)
- Modify: `test/widget/screens/auth_wrapper_test.dart:40-77` (توقيع `FakeInteractiveAuthNotifier.loginWithEmail`)
- Test: `test/unit/providers/auth_provider_test.dart:396-431`

**Interfaces:**
- Consumes: `AuthRepository.signIn(email, password)` (كما هو، بلا تغيير).
- Produces: `loginWithEmail(String email, String password, {String? fullName, String? phoneNumber, UserType? userType, ...})` — `userType` يصبح `UserType?` افتراضه `null`؛ `null` يعني "بوابة عامة: ثِق بالنوع الفعلي من المستند". باقي المستدعين (شاشة الأدمن `userType: UserType.admin`، مسارات الهاتف/التسجيل بأنواعها الصريحة) لا يتغيرون.
- الحارس الثالث في `_handleLoginSuccess` يبقى كما هو شرطه `requestedType != null` — مع `null` يُتخطى.

- [ ] **Step 1: عدّل الاختبار الموجود ليقيد الدلالة الجديدة + أضف اختبار الانحدار (TDD: أحمر أولاً)**

في `test/unit/providers/auth_provider_test.dart` — group `'AuthProvider - User Type Validation'`:

عدّل اختبار `should reject login when user type mismatch` (السطر ~397) ليصبح رفضاً عند التمرير **الصريح** لنوع خاطئ (هذا ما تفرضه البوابات المتخصصة كهاتف/أدمن):

```dart
    test('should reject login when an explicit user type mismatches', () async {
      // Arrange
      const email = 'doctor@test.com';
      const password = 'password123';
      final doctorUser = UserFixtures.createDoctor(email: email);

      when(
        mockAuthRepository.getCurrentUser(),
      ).thenAnswer((_) async => const Left(ServerFailure('No user')));
      when(
        mockAuthRepository.signIn(email: email, password: password),
      ).thenAnswer((_) async => Right(doctorUser));
      when(
        mockAuthRepository.signOut(),
      ).thenAnswer((_) async => const Right(unit));

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Act — explicit wrong portal type (e.g. phone-login tab set to patient)
      await container
          .read(authProvider.notifier)
          .loginWithEmail(
            email,
            password,
            userType: UserType.patient,
          );

      // Assert
      final state = container.read(authProvider);
      expect(state.isAuthenticated, false);
      expect(state.error, isNotNull);
      expect(state.error, contains('بيانات الدخول غير صحيحة'));

      verify(mockAuthRepository.signOut()).called(1);
    });
```

ثم أضف تحته اختبار الانحدار الجديد (هذا هو اختبار الارتداد):

```dart
    test(
      'generic login without explicit type must NOT sign out a doctor (web bounce regression)',
      () async {
        // Arrange
        const email = 'qw@test.com';
        const password = 'password123';
        final doctorUser = UserFixtures.createDoctor(email: email);

        when(
          mockAuthRepository.getCurrentUser(),
        ).thenAnswer((_) async => const Left(ServerFailure('No user')));
        when(
          mockAuthRepository.signIn(email: email, password: password),
        ).thenAnswer((_) async => Right(doctorUser));
        when(
          mockAuthRepository.signOut(),
        ).thenAnswer((_) async => const Right(unit));

        final container = ProviderContainer();
        addTearDown(container.dispose);

        // Act — exactly what LoginScreen._handleLogin does (no userType)
        await container
            .read(authProvider.notifier)
            .loginWithEmail(email, password);

        // Assert — doctor stays authenticated, no sign-out, no error
        final state = container.read(authProvider);
        expect(state.isAuthenticated, true);
        expect(state.user?.userType, UserType.doctor);
        expect(state.error, isNull);
        verifyNever(mockAuthRepository.signOut());
      },
    );
```

- [ ] **Step 2: شغّل الاختبارين وتأكد أن الجديد يفشل (أحمر)**

Run: `flutter test test/unit/providers/auth_provider_test.dart --plain-name "generic login without explicit type must NOT sign out a doctor"`
Expected: FAIL — `expected: true, actual: false` (الحارس يوقع الطبيب حالياً). اختبار "explicit mismatch" المعدّل يمرّ أصلاً (السلوك القديم يظل للتمرير الصريح).

- [ ] **Step 3: نفّذ التغيير الأدنى**

في `lib/features/auth/providers/auth_provider.dart` غيّر التوقيع (السطر ~243):

```dart
  Future<void> loginWithEmail(
    String email,
    String password, {
    String? fullName,
    String? phoneNumber,
    UserType? userType,
    String? licenseNumber,
    List<String>? specializations,
    String? clinicType,
    String? clinicName,
    String? clinicAddress,
    List<String>? consultationTypes,
    String? username,
    bool isRegistration = false,
  }) async {
```

(الحيد الوحيد: `UserType userType = UserType.patient` → `UserType? userType`.) ثم داخل الفرع `if (isRegistration)` resolve النوع غير الفارغ محلياً — **فقط** فرع التسجيل يحتاج هذا لأن `AuthRepository.signUp` يتطلب `required UserType userType`:

```dart
    if (isRegistration) {
      // Registration flow (دلالة التسجيل الافتراضية تبقى patient كما كانت)
      final registrationUserType = userType ?? UserType.patient;
      final result = await _authRepository.signUp(
        email: email,
        password: password,
        fullName: fullName ?? email.split('@').first,
        userType: registrationUserType,
        ...
```

في `lib/features/auth/presentation/screens/login_screen.dart` (~السطر 84) مرّر null صراحةً لمنع رجوع الخلل بتغيير الافتراضي مستقبلاً:

```dart
    if (_formKey.currentState!.validate()) {
      // الشاشة العامة تخدم مريضاً وطبيباً: null = ثق بنوع المستند الفعلي
      // (التوجيه مسؤولية AuthWrapper) — قيمة صريحة هنا تمنع كسر الطبيب
      // إذا تغير الافتراضي مستقبلاً.
      await ref
          .read(authProvider.notifier)
          .loginWithEmail(
            _emailController.text.trim(),
            _passwordController.text,
            userType: null,
          );
    }
```

- [ ] **Step 4: حدّث التوقيع في fake اختبار الـwidget (مراجعة #2)**

في `test/widget/screens/auth_wrapper_test.dart` (~السطر 40-77) غيّر توقيع `FakeInteractiveAuthNotifier.loginWithEmail` ورد المعامل ذي الصلة في `onLogin` إلى النوع الفارغ:

```dart
  @override
  Future<void> loginWithEmail(
    String email,
    String password, {
    String? fullName,
    String? phoneNumber,
    UserType? userType,
    String? licenseNumber,
    List<String>? specializations,
    String? clinicType,
    String? clinicName,
    String? clinicAddress,
    List<String>? consultationTypes,
    String? username,
    bool isRegistration = false,
  }) async {
    onLogin(userType ?? UserType.patient);
  }
```

(إن كان الـfake يمرر `userType` إلى `onLogin(required UserType)` مباشرة، فمرر `userType ?? UserType.patient` كما أعلاه حتى يبقى callback غير فارغ — اختبارات الـwidget نفسها لا تتغير.)

- [ ] **Step 5: شغّل الاختبارين وتأكد أنهما يمران (أخضر)**

Run: `flutter test test/unit/providers/auth_provider_test.dart --plain-name "generic login without explicit type must NOT sign out a doctor"` ثم `--plain-name "should reject login when an explicit user type mismatches"`
Expected: PASS كلاهما. وتحقق من اختبارَي التسجيل (مراجعة #3): `flutter test test/unit/providers/auth_provider_test.dart --plain-name "should register new user successfully" --plain-name "should handle registration failure"` — PASS.

- [ ] **Step 6: Commit**

```bash
git add lib/features/auth/providers/auth_provider.dart lib/features/auth/presentation/screens/login_screen.dart test/unit/providers/auth_provider_test.dart
git commit -m "fix(auth): generic web login no longer force-signs-out doctors (userType nullable)"
```

### Task 2: تصفير الحالة كاملة في حرائق `_handleLoginSuccess` (قتل بصمة hasUser=true)

**Files:**
- Modify: `lib/features/auth/providers/auth_provider.dart:474-539` (الحرائق 1-3)
- Test: `test/unit/providers/auth_provider_test.dart` (نفس group)

**Interfaces:**
- Produces: بعد أي حارس (موافقة معلقة/حساب معطل/عدم تطابق صريح): `state.user == null` و`state.isAuthenticated == false` — تطابق سلوك `logout()` الموجود (`state = AuthState()`).

- [ ] **Step 1: أضف اختبار الحالة المتسقة مبذوراً بسباق الإنتاج الحقيقي (أحمر أولاً)** — مراجعة #4/#5

المفتاح: نُبذر `state.user` عبر `getCurrentUser() → Right(doctorUser)` — نفس ما يفعله `authStateChanges` في الإنتاج (السطر 49 في setUp يجعل `authStateChanges` فارغاً، لكن constructor ينادي `_checkCurrentUser()` مرة واحدة مباشرة فتُبذر الحالة قبل `loginWithEmail`):

في نفس group الاختبار أضف الثلاثة:

```dart
    test(
      'explicit mismatch leaves NO stale user in state (hasUser must be false)',
      () async {
        // Arrange — seed state.user via the constructor's initial
        // _checkCurrentUser, mirroring the production authStateChanges race.
        const email = 'doctor@test.com';
        const password = 'password123';
        final doctorUser = UserFixtures.createDoctor(email: email);

        when(mockAuthRepository.getCurrentUser())
            .thenAnswer((_) async => Right(doctorUser));
        when(
          mockAuthRepository.signIn(email: email, password: password),
        ).thenAnswer((_) async => Right(doctorUser));
        when(
          mockAuthRepository.signOut(),
        ).thenAnswer((_) async => const Right(unit));

        final container = ProviderContainer();
        addTearDown(container.dispose);
        await Future<void>.delayed(Duration.zero); // let _checkCurrentUser land

        // Act
        await container
            .read(authProvider.notifier)
            .loginWithEmail(
              email,
              password,
              userType: UserType.patient,
            );

        // Assert
        final state = container.read(authProvider);
        expect(state.isAuthenticated, false);
        expect(state.user, isNull, reason: 'copyWith cannot null the user; '
            'guard paths must reset state like logout() does');
      },
    );

    test(
      'pending-approval guard leaves NO stale user in state',
      () async {
        const email = 'newdoctor@test.com';
        final pendingDoctor =
            UserFixtures.createDoctor(email: email).copyWith(isApproved: false);

        when(mockAuthRepository.getCurrentUser())
            .thenAnswer((_) async => Right(pendingDoctor));
        when(
          mockAuthRepository.signIn(email: email, password: 'password123'),
        ).thenAnswer((_) async => Right(pendingDoctor));
        when(
          mockAuthRepository.signOut(),
        ).thenAnswer((_) async => const Right(unit));

        final container = ProviderContainer();
        addTearDown(container.dispose);
        await Future<void>.delayed(Duration.zero);

        await container
            .read(authProvider.notifier)
            .loginWithEmail(email, 'password123', userType: UserType.doctor);

        final state = container.read(authProvider);
        expect(state.isAuthenticated, false);
        expect(state.user, isNull);
        verify(mockAuthRepository.signOut()).called(1);
      },
    );

    test(
      'inactive-account guard leaves NO stale user in state',
      () async {
        const email = 'disabled@test.com';
        final inactiveUser =
            UserFixtures.createDoctor(email: email).copyWith(isActive: false);

        when(mockAuthRepository.getCurrentUser())
            .thenAnswer((_) async => Right(inactiveUser));
        when(
          mockAuthRepository.signIn(email: email, password: 'password123'),
        ).thenAnswer((_) async => Right(inactiveUser));
        when(
          mockAuthRepository.signOut(),
        ).thenAnswer((_) async => const Right(unit));

        final container = ProviderContainer();
        addTearDown(container.dispose);
        await Future<void>.delayed(Duration.zero);

        await container
            .read(authProvider.notifier)
            .loginWithEmail(email, 'password123', userType: UserType.doctor);

        final state = container.read(authProvider);
        expect(state.isAuthenticated, false);
        expect(state.user, isNull);
        verify(mockAuthRepository.signOut()).called(1);
      },
    );
```

(إن لم تتوفر `copyWith(isApproved:)`/`copyWith(isActive:)` في `UserFixtures.createDoctor` المولَّد، استخدم الحقول عبر `UserModel` constructor بنفس القيم الموجودة في `user_fixtures.dart` — راجع الملف قبل الكتابة.)

- [ ] **Step 2: شغّله وتأكد أنه يفشل (أحمر)**

Run: `flutter test test/unit/providers/auth_provider_test.dart --plain-name "explicit mismatch leaves NO stale user"`
Expected: FAIL — `state.user` ليس null (copyWith احتفظ بالطبيب).

- [ ] **Step 3: استبدل `copyWith` بتصفير كامل في الحرائق الثلاثة**

في `lib/features/auth/providers/auth_provider.dart` — داخل `_handleLoginSuccess`، كل حارس يستبدل كتلة `state = state.copyWith(...)` الخاصة به بـ:

حارس الموافقة المعلقة (~السطر 484):

```dart
      await _authRepository.signOut();
      state = AuthState(
        isLoading: false,
        isPhoneLoading: false,
        error: 'Your account is pending admin approval.',
      );
      return;
```

حارس الحساب المعطل (~السطر 506):

```dart
      await _authRepository.signOut();
      state = AuthState(
        isLoading: false,
        isPhoneLoading: false,
        error: 'الحساب معطّل، برجاء التواصل مع الدعم.',
      );
      return;
```

حارس عدم تطابق النوع (~السطر 523):

```dart
      await _authRepository.signOut();
      String label(UserType t) => switch (t) {
        UserType.doctor => 'طبيب',
        UserType.patient => 'مريض',
        UserType.admin => 'مسؤول',
      };
      final actualType = label(user.userType);
      final requestedTypeLabel = label(requestedType!);
      state = AuthState(
        isLoading: false,
        isPhoneLoading: false,
        error:
            'بيانات الدخول غير صحيحة. هذا الحساب مسجل كـ $actualType، يرجى استخدام خيار تسجيل دخول $requestedTypeLabel.',
      );
      return;
```

(ملاحظة: في الحارس الثالث `requestedType` صار غير-null قطعياً هنا لأن الشرط `requestedType != null` فوقه؛ استخدم `requestedType!` أو ارفع فحص null للأعلى كما هو — الأسطر الحالية تستخدمه أصلاً في label الثاني.)

- [ ] **Step 4: شغّل الاختبار الجديد + كامل ملف auth_provider_test (أخضر)**

Run: `flutter test test/unit/providers/auth_provider_test.dart`
Expected: PASS كامل الملف (بما فيها اختبارات الأدمن الموجودة "admin login succeeds regardless..." — لأنها تمرر صراحةً ولا تمس).

- [ ] **Step 5: Commit**

```bash
git add lib/features/auth/providers/auth_provider.dart test/unit/providers/auth_provider_test.dart
git commit -m "fix(auth): guard paths reset auth state fully — no stale user after forced sign-out"
```

### Task 3: clean-code-guard + test-guard + تحليل + baseline كامل

- [ ] **Step 1:** شغّل مهارة `clean-code-guard` على diff الملفين في `lib/` وأصلح أي مخالفة.
- [ ] **Step 2:** شغّل مهارة `test-guard` على تعديلات `test/unit/providers/auth_provider_test.dart` وعالج must-fix.
- [ ] **Step 3:** `dart analyze` — لا مشاكل جديدة (قارن مع `scratch/analyze-baseline.log`).
- [ ] **Step 4:** `flutter test` كامل؛ قارن عدد الإخفاقات مع baseline ~183 (عبر `git stash` إن لزم للحصول على baseline مطابق). أي فشل جديد يتعدى baseline = إيقاف ومعالجة.
- [ ] **Step 5:** Commit أي تعديلات ناتجة عن الحراس إن وجدت.

### Task 4: نشر حي وتحقق E2E (كروم حقيقي + CDP)

- [ ] **Step 1:** `./build_web.ps1` (إلزامي قبل أي نشر ويب) ثم نشر hosting للمشروع `elajtech-fc804`.
- [ ] **Step 2:** تحقق REST أن الدوال/الويب حية (نسخة جديدة عبر `?v=` cache-buster + hardreload `scratch/p3_hardreload.js`).
- [ ] **Step 3:** E2E الطبيب: دخول حساب الطبيب (انظر info.txt) → اللوحة تظهر → **ثبات ≥ 2 دقيقة** بلا ارتداد (لقطات + كونسول مؤرشف بـ`scratch/dbg_console2.js`) → reload → الجلسة تصمد وتعود للوحة → لا `🚫 patient redirect` ولا `Uncaught Error` جديد في الكونسول.
- [ ] **Step 4:** E2E المريض (انحدار): دخول حساب المريض (انظر info.txt) → لوحة المريض → ثبات دقيقة → reload → صمود.
- [ ] **Step 5:** E2E الأدمن (انحدار سريع): بوابة الأدمن تدخل وتثبت (الحرائق تعدلت سلوك الحالة بعد signOut فقط).
- [ ] **Step 6:** Commit أي تعديلات توثيقية + تحديث الذاكرة (السبب الجذري + درس "المعاملات ذات الافتراضات الدلالية" + درس "اختبار يرمّز سلوكاً خاطئاً").

## Success Criteria (من أمر المهمة)

- دخول الطبيب على ويب PWA يثبت: لا ارتداد، الجلسة تنجو من reload، لا استثناء Uncaught جديد أثناء الدخول وبعده.
- مسار المريض ومسار الأدمن بلا انحدار.
- الاختبارات: اختبار الانحدار الجديد أخضر، ولا تجاوز baseline.
