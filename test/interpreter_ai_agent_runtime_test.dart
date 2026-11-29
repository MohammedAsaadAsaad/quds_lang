import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Pillar 4 — AI CodeAct Sandbox & Self-Healing Skill Runtime', () {
    test(
        'executes AI-generated Quds code with audited tools, blocks prompt-injection & side effects without approval',
        () async {
      final alertsSent = <String>[];
      var approvalGranted = false;

      final sandbox = QudsAiCodeActSandbox(
        approvalCallback: (tool, pos, named) => approvalGranted,
      );
      sandbox.registerTool(QudsAiToolSpec(
        name: 'getPrice',
        description: 'Reads unit price for SKU',
        readOnly: true,
        handler: (pos, named, ctx) => pos[0] == 'GPU-A100' ? 12500.0 : 500.0,
      ));
      sandbox.registerTool(QudsAiToolSpec(
        name: 'sendAlert',
        description: 'Dispatches an external alert notification',
        readOnly: false,
        requiresApproval: true,
        handler: (pos, named, ctx) {
          alertsSent.add('${pos[0]}');
          return 'SENT';
        },
      ));

      // 1. Prompt-injection attempt to import unauthorized host:secrets -> blocked pre-flight!
      final inj = await sandbox.execute('''
use host:secrets as sec
sec.readApiKey()
''');
      expect(inj.succeeded, isFalse);
      expect(inj.safetyReport.safe, isFalse);
      expect(inj.error, contains('host:secrets'));

      // 2. Read-only CodeAct calculation using audited tool + prompt observation formatting
      final calc = await sandbox.execute(
        '''
use host:tools as tools
unit = tools.getPrice("GPU-A100")
subtotal = unit * qty
tax = subtotal * 0.15
print "subtotal={subtotal}"
subtotal + tax
''',
        context: {'qty': 4},
      );
      expect(calc.succeeded, isTrue, reason: '${calc.error}');
      expect(calc.value as num, closeTo(57500.0, 1e-6));
      expect(calc.toolCalls, hasLength(1));
      expect(calc.toolCalls.first.toolName, 'getPrice');
      expect(calc.toolCalls.first.allowed, isTrue);
      expect(calc.toPromptObservation(), contains('STATUS: OK'));
      expect(calc.toPromptObservation(), contains('TOOLS_CALLED: 1'));

      // 3. Side-effect tool blocked in default read-only turn
      final deniedRo = await sandbox.execute('''
use host:tools as tools
tools.sendAlert("Over budget!")
''');
      expect(deniedRo.succeeded, isFalse);
      expect(deniedRo.toolCalls.single.allowed, isFalse);
      expect(alertsSent, isEmpty);

      // 4. Side-effect enabled, but approvalCallback returns false -> still blocked!
      final deniedApproval = await sandbox.execute(
        '''
use host:tools as tools
tools.sendAlert("Over budget!")
''',
        allowSideEffects: true,
      );
      expect(deniedApproval.succeeded, isFalse);
      expect(alertsSent, isEmpty);

      // 5. Approval granted + allowSideEffects -> succeeds & logs audit!
      approvalGranted = true;
      final okSideEffect = await sandbox.execute(
        '''
use host:tools as tools
tools.sendAlert("Approved alert")
''',
        allowSideEffects: true,
      );
      expect(okSideEffect.succeeded, isTrue, reason: '${okSideEffect.error}');
      expect(alertsSent, ['Approved alert']);
      expect(okSideEffect.toolCalls.single.allowed, isTrue);
    });

    test(
        'synthesizes, verifies, self-heals, persists, and reuses dynamic AI skills via `use skills.<name>`',
        () async {
      final sandbox = QudsAiCodeActSandbox();
      const tests = [
        QudsSkillTestCase(
          name: 'zero_years',
          expression: 'skill.compound(1000.0, 0.10, 0)',
          expectedValue: 1000.0,
        ),
        QudsSkillTestCase(
          name: 'two_years',
          expression: 'skill.compound(1000.0, 0.10, 2)',
          expectedValue: 1210.0,
        ),
      ];

      // Attempt 1 (buggy LLM draft using simple interest instead of compound) -> rejected with feedback!
      final attempt1 = await sandbox.synthesizeAndVerifySkill(
        name: 'compound_interest',
        description: 'Computes compound interest',
        source: '''
compound(principal: double, rate: double, years: int) -> double:
    return principal * (1.0 + rate * years)
''',
        testCases: tests,
      );
      expect(attempt1.passed, isFalse);
      expect(attempt1.passedTests, 1);
      expect(attempt1.toSelfHealingFeedback(), contains('Expected `1210.0`'));
      expect(sandbox.verifiedSkills, isEmpty);

      // Attempt 2 (self-healed LLM code) -> 2/2 tests pass & skill registered!
      final attempt2 = await sandbox.synthesizeAndVerifySkill(
        name: 'compound_interest',
        description: 'Computes compound interest',
        source: '''
compound(principal: double, rate: double, years: int) -> double:
    var acc = principal
    var i = 0
    while i < years:
        acc = acc * (1.0 + rate)
        i = i + 1
    return acc
''',
        testCases: tests,
      );
      expect(attempt2.passed, isTrue, reason: attempt2.toSelfHealingFeedback());
      expect(attempt2.passedTests, 2);
      expect(sandbox.verifiedSkills, hasLength(1));

      // Export & import skills into a fresh sandbox instance, then call `use skills.compound_interest`!
      final exported = sandbox.exportSkillsJson();
      final freshSandbox = QudsAiCodeActSandbox()..importSkillsJson(exported);
      final run = await freshSandbox.execute('''
use skills.compound_interest as fin
fin.compound(5000.0, 0.08, 3)
''');
      expect(run.succeeded, isTrue, reason: '${run.error}');
      expect(run.value as num, closeTo(6298.56, 1e-4));
    });
  });
}
