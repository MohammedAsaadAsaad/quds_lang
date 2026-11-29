/// Pure-Dart CLI Example — Pillar 4: AI CodeAct Sandbox & Self-Healing Skill Runtime.
/// Run with: `dart run example/ai_codeact_skills_demo.dart`
library;

import 'package:quds/interpreter.dart';

Future<void> main() async {
  final sandbox = QudsAiCodeActSandbox();
  sandbox.registerTool(QudsAiToolSpec(
    name: 'fetchRevenue',
    description: 'Returns quarterly revenue array',
    readOnly: true,
    handler: (pos, named, ctx) => [120.0, 148.0, 175.0, 210.0],
  ));

  // 1. Teach the agent a verified reusable skill (`skills.growth_stats`)
  final verify = await sandbox.synthesizeAndVerifySkill(
    name: 'growth_stats',
    description: 'Computes percentage growth from first to last period',
    source: '''
pctGrowth(values: List) -> double:
    first = values[0]
    last = values[values.length - 1]
    return ((last - first) / first) * 100.0
''',
    testCases: const [
      QudsSkillTestCase(
        name: 'double_growth',
        expression: 'skill.pctGrowth([100.0, 150.0, 200.0])',
        expectedValue: 100.0,
      ),
    ],
  );
  print('[Skill Synthesis] ${verify.toSelfHealingFeedback()}');

  // 2. Run a CodeAct turn combining host:tools + the learned skill!
  final turn = await sandbox.execute('''
use host:tools as tools
use skills.growth_stats as stats

rev = tools.fetchRevenue()
g = stats.pctGrowth(rev)
print "Quarterly Growth = {g}%"
g
''');
  print('[CodeAct Observation]\n${turn.toPromptObservation()}');

  // 3. Demonstrate prompt-injection rejection
  final attack =
      await sandbox.execute('use host:shell as sh\nsh.exec("rm -rf /")');
  print(
      '[Prompt-Injection Defense] blocked=${!attack.succeeded} reason=${attack.error}');
}
