/// The areas of the science page, in its order.
enum ScienceGroup {
  strength('Strength'),
  volume('Recovery and volume'),
  cardio('Cardio'),
  stretching('Stretching'),
  waterFood('Water and food'),
  bodyWeight('Body weight');

  const ScienceGroup(this.title);

  final String title;
}

/// One rule the app follows, in plain words, with the short citation and
/// link of its source and the sections of `docs/formulas.md` it stands for.
typedef ScienceRule = ({
  ScienceGroup group,
  String rule,
  String source,
  String url,
  List<int> sections,
});

const scienceNote =
    'Each rule Repsilon uses to turn your numbers into advice, with the '
    'research behind it. Where no study sets the number, the rule says so. '
    'Tap a rule to read its source.';

const List<ScienceRule> scienceRules = [
  (
    group: ScienceGroup.strength,
    rule:
        'Estimated 1RM uses the Epley formula, which lands within about 5% of '
        'the average reps at each %1RM across 269 studies (the leg press runs '
        'higher).',
    source: 'Nuzzo et al., Sports Med 2024',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC10933212/',
    sections: [1],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'A set of more than 12 reps counts as 12, since long sets predict '
        "a max poorly (the study advises at most 10; 12 is the app's cap).",
    source: 'Reynolds et al., J Strength Cond Res 2006',
    url: 'https://pubmed.ncbi.nlm.nih.gov/16937972/',
    sections: [1],
  ),
  (
    group: ScienceGroup.strength,
    rule: 'An RPE converts to reps in reserve: RPE 9 means one more rep was left.',
    source: 'Zourdos et al., J Strength Cond Res 2016',
    url: 'https://pubmed.ncbi.nlm.nih.gov/26049792/',
    sections: [2],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'A set counts as the reps done plus the reps left in reserve when '
        'the app estimates your max.',
    source: 'Helms et al., Strength Cond J 2016',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC4961270/',
    sections: [2],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Suggested weights aim to leave 2 reps in reserve on main lifts and 3 on '
        'accessories, inside the 2 to 3 ACSM advises; which lifts get 2 is '
        "the app's own choice.",
    source: 'Currier et al., ACSM position stand, Med Sci Sports Exerc 2026',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/',
    sections: [2],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'A set logged without an RPE is taken as 2 reps short of failure, and the '
        'estimate moves 40% toward a better set, 15% toward a worse one. '
        "These are the app's own settings.",
    source: 'Halperin et al., Sports Med 2022',
    url: 'https://pubmed.ncbi.nlm.nih.gov/34542869/',
    sections: [2],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Standings compare you with lifters of your sex, age and body weight '
        "at their first raw, drug-tested meet, the app's own cut of the meet "
        'results van den Hoek et al. used for their norms.',
    source: 'van den Hoek et al., J Sci Med Sport 2024',
    url: 'https://pubmed.ncbi.nlm.nih.gov/39060209/',
    sections: [3],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Your standing uses your best lift of the last 90 days, a window the '
        'app chose; strength fades slowly after a break.',
    source: 'Mujika & Padilla, Sports Med 2000',
    url: 'https://pubmed.ncbi.nlm.nih.gov/10999420/',
    sections: [3],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Rest is 3 minutes for sets of 1 to 5 reps, 2 for 6 to 10, and 1 to '
        '1.5 for lighter work.',
    source: 'ACSM position stand, Med Sci Sports Exerc 2009',
    url: 'https://pubmed.ncbi.nlm.nih.gov/19204579/',
    sections: [12],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        "GZCLP's stages and resets follow the program as its author wrote it: "
        'a stage passes when its reps add up to its sets × reps. Starting '
        "weights of 85% and 65% of a 5RM come from the same post's reset and "
        'T2 guidance.',
    source: 'Lefever, GZCL Applications & Adaptations, 2016',
    url: 'https://swoleateveryheight.blogspot.com/2016/02/gzcl-applications-adaptations.html',
    sections: [13],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Weight goes up 5 lb for the upper body and 10 lb for the lower, '
        'about the 2 to 10% steps ACSM advises at typical loads.',
    source: 'ACSM position stand, Med Sci Sports Exerc 2009',
    url: 'https://pubmed.ncbi.nlm.nih.gov/19204579/',
    sections: [13],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Preset programs run 3 sets of 12, 10, then 8 reps as the weight rises. '
        "The numbers are the app's own; how you progress matters less than "
        'progressing.',
    source: 'Currier et al., ACSM position stand, Med Sci Sports Exerc 2026',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/',
    sections: [14],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Warm-ups before a main lift: 5 reps at 40%, 5 at 60% and 3 at 80% '
        'of the work weight, modeled on the standard 1RM-test warm-up (5 to 10 '
        'reps at 40 to 60% of max, then 3 to 5 at 60 to 80%).',
    source: 'Parpa et al., Muscles 2025',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12550948/',
    sections: [15],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'A push-up counts as 64% of body weight and a knee push-up 49%, the '
        'peak force measured on a force plate.',
    source: 'Wurm, Ebben et al., ISBS 2010',
    url: 'https://ojs.ub.uni-konstanz.de/cpa/article/view/4457/4146',
    sections: [16],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'A squat moves about 88% of body weight and a dip about 96%: all of '
        'you but the shanks and feet, or the forearms and hands, by measured '
        'segment masses.',
    source: 'de Leva, J Biomech 1996',
    url: 'https://doi.org/10.1016/0021-9290(95)00178-6',
    sections: [16],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'An inverted row counts as 70% of body weight, between the 69% and '
        '73% measured on the straps with the body near flat; a steeper body '
        'carries less.',
    source: 'Vural et al., PLoS One 2023',
    url: 'https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0291608',
    sections: [16],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'A Bulgarian split squat counts as 60% of body weight, inside the 55 '
        'to 64% the front foot carries at the bottom; the back leg helps too.',
    source: 'Arakawa et al., Int J Exerc Sci 2025',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12408075/',
    sections: [16],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        "A new exercise's first weight comes from your last workout, by the "
        'Epley formula run backwards, which sits close to the average reps at '
        'each %1RM across 269 studies.',
    source: 'Nuzzo et al., Sports Med 2024',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC10933212/',
    sections: [19],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Each preset trains every muscle; full body reaches twice a week at '
        'three workouts a week, upper, lower and GZCLP at four.',
    source: 'Currier et al., ACSM position stand, Med Sci Sports Exerc 2026',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/',
    sections: [22],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'With no 5RM entered, every lift starts light (the empty bar, 95 lb on '
        "the deadlift) and the program adds weight as you go. The numbers are "
        "the app's own; the program picked for your goal follows how often "
        'each preset trains a muscle.',
    source: 'Schoenfeld et al., J Strength Cond Res 2017',
    url: 'https://pubmed.ncbi.nlm.nih.gov/28834797/',
    sections: [28],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Workouts with no clock count each set as 3 minutes, the set and its '
        "rest: the app's own estimate, inside the 1 to 5 minute rests ACSM "
        'advises.',
    source: 'ACSM position stand, Med Sci Sports Exerc 2009',
    url: 'https://pubmed.ncbi.nlm.nih.gov/19204579/',
    sections: [26],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'A set not yet logged shows in gray the weight of the set before it, '
        'and its target reps, or fewer after a set that fell short at that '
        'weight: reps drop from set to set at a fixed load.',
    source: 'Miranda et al., J Strength Cond Res 2007',
    url: 'https://pubmed.ncbi.nlm.nih.gov/18076244/',
    sections: [30],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Learn in this order starts push-ups with incline and knee push-ups, '
        'which carry about half your weight against two thirds for a push-up.',
    source: 'Wurm, Ebben et al., ISBS 2010',
    url: 'https://ojs.ub.uni-konstanz.de/cpa/article/view/4457/4146',
    sections: [27],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'A program you build suggests 3 sets of 5 for a barbell lift and 3 '
        'sets of 8 to 10 for the rest, adding weight once you beat the reps, '
        'as ACSM advises for new lifters.',
    source: 'ACSM position stand, Med Sci Sports Exerc 2009',
    url: 'https://pubmed.ncbi.nlm.nih.gov/19204579/',
    sections: [29],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'Adding reps and adding weight both build muscle, so a program you '
        'build offers either. Adding weight only once every 1 to 4 weeks is the '
        "app's own option.",
    source: 'Plotkin et al., PeerJ 2022',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC9528903/',
    sections: [29],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        'The Basic beginner routine adds weight every workout whose 3 sets '
        'reach 15 reps, and takes 10% off when they fall short.',
    source: 'r/Fitness Basic Beginner Routine, The Fitness Wiki',
    url: 'https://thefitness.wiki/routines/r-fitness-basic-beginner-routine/',
    sections: [31],
  ),
  (
    group: ScienceGroup.strength,
    rule:
        "5/3/1 works at 85, 90 and 95% of a training max, 90% of your "
        'estimated 1RM, and raises it 5 lb on presses and 10 lb on squats and '
        'deadlifts after each 3 weeks.',
    source: '5/3/1 Primer, The Fitness Wiki',
    url: 'https://thefitness.wiki/5-3-1-primer/',
    sections: [31],
  ),
  (
    group: ScienceGroup.volume,
    rule: 'Ten sets a week fills a muscle on the Sets view.',
    source: 'Currier et al., ACSM position stand, Med Sci Sports Exerc 2026',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/',
    sections: [4],
  ),
  (
    group: ScienceGroup.volume,
    rule:
        'The Sets view counts a set once for the muscles it trains and half '
        'for the muscles that help, the count that fit the data best.',
    source: 'Pelland et al., Sports Med 2026',
    url: 'https://pubmed.ncbi.nlm.nih.gov/41343037/',
    sections: [4],
  ),
  (
    group: ScienceGroup.volume,
    rule:
        "Progress' week view aims at 10 sets per muscle group, a helping "
        "muscle's set counting half.",
    source: 'Currier et al., ACSM position stand, Med Sci Sports Exerc 2026',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/',
    sections: [5],
  ),
  (
    group: ScienceGroup.volume,
    rule:
        'Recovery counts a set to failure as 3 sets, so it recovers slower, '
        'as the study found. Each set fades over about 24 hours for big '
        "muscles and 18 for small ones, the app's own estimate.",
    source: 'Morán-Navarro et al., Eur J Appl Physiol 2017',
    url: 'https://pubmed.ncbi.nlm.nih.gov/28965198/',
    sections: [6],
  ),
  (
    group: ScienceGroup.volume,
    rule:
        'The 3 comes from the fatigue right after six bench sets: sets to '
        'failure slowed the bar three times as much as sets left 3 reps short.',
    source: 'Refalo et al., Sports Med Open 2023',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC9908800/',
    sections: [6],
  ),
  (
    group: ScienceGroup.volume,
    rule:
        'Untrained shades a muscle fully after 14 days without training, a '
        'nudge the app chose. ACSM advises training every major muscle at '
        'least twice a week.',
    source: 'Currier et al., ACSM position stand, Med Sci Sports Exerc 2026',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/',
    sections: [7],
  ),
  (
    group: ScienceGroup.volume,
    rule:
        'Train at home suggests muscles rested 2 days or more, the 48 hours '
        'ACSM advises between sessions for a muscle, with 3 sets of 10 to 15 '
        "bodyweight reps, the app's own choice.",
    source: 'Garber et al., ACSM position stand, Med Sci Sports Exerc 2011',
    url: 'https://pubmed.ncbi.nlm.nih.gov/21694556/',
    sections: [23],
  ),
  (
    group: ScienceGroup.cardio,
    rule:
        "Cardio calories are the activity's MET × body weight × hours, "
        'METs from the 2024 Compendium.',
    source: 'Herrmann et al., J Sport Health Sci 2024',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC10818145/',
    sections: [8],
  ),
  (
    group: ScienceGroup.cardio,
    rule:
        'The calendar weighs a cardio session by minutes × effort (RPE). '
        "With no RPE logged it assumes 6, the app's own choice.",
    source: 'Haddad et al., Front Neurosci 2017',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC5673663/',
    sections: [20],
  ),
  (
    group: ScienceGroup.cardio,
    rule:
        'The weekly cardio goal starts at 150 minutes, the bottom of the '
        'WHO range for moderate activity; a setup plan with cardio sets the '
        'minutes its time a week has room for.',
    source: 'Bull et al., WHO guidelines, Br J Sports Med 2020',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC7719906/',
    sections: [24],
  ),
  (
    group: ScienceGroup.stretching,
    rule:
        'Warm-up routines keep static holds under 60 seconds a muscle and '
        'lean on moving stretches.',
    source: 'Behm et al., Appl Physiol Nutr Metab 2016',
    url: 'https://pubmed.ncbi.nlm.nih.gov/26642915/',
    sections: [11],
  ),
  (
    group: ScienceGroup.stretching,
    rule:
        "One-sided library stretches hold 30 seconds a side, the top of ACSM's "
        "10 to 30 second hold; ACSM's 60 seconds per exercise takes two holds "
        'a side. Two-sided ones hold 25 to 45 seconds.',
    source: 'Garber et al., ACSM position stand, Med Sci Sports Exerc 2011',
    url: 'https://pubmed.ncbi.nlm.nih.gov/21694556/',
    sections: [11],
  ),
  (
    group: ScienceGroup.waterFood,
    rule:
        'Daily water starts at 30 ml per kg of body weight, 2.5 L with no '
        "weigh-in. No guideline found sets water per kg; this is the app's "
        'own rule.',
    source: 'Armstrong & Johnson, Nutrients 2018',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC6315424/',
    sections: [9],
  ),
  (
    group: ScienceGroup.waterFood,
    rule:
        'Exercise adds 1 L an hour of cardio, from sweat rates, and 0.5 L an '
        'hour of lifting, for which no measured rate was found.',
    source: 'Barnes et al., J Sports Sci 2019',
    url: 'https://pubmed.ncbi.nlm.nih.gov/31230518/',
    sections: [9],
  ),
  (
    group: ScienceGroup.waterFood,
    rule:
        'Water reminders expect sips spread over 14 waking hours and nudge '
        "when 500 ml behind. These are the app's own settings.",
    source: 'McDermott et al., NATA statement, J Athl Train 2017',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC5634236/',
    sections: [10],
  ),
  (
    group: ScienceGroup.waterFood,
    rule:
        'A meal photo shows a calorie range, since a photo shows no portion '
        'size; plain foods come from USDA values.',
    source: 'USDA FoodData Central (SR Legacy, 2018)',
    url: 'https://fdc.nal.usda.gov/',
    sections: [17],
  ),
  (
    group: ScienceGroup.waterFood,
    rule: 'Food energy in kilojoules converts at 4.184 kJ per kcal.',
    source: 'NIST, Guide to the SI, SP 811',
    url: 'https://www.nist.gov/pml/special-publication-811/nist-guide-si-appendix-b-conversion-factors/nist-guide-si-appendix-b8',
    sections: [21],
  ),
  (
    group: ScienceGroup.bodyWeight,
    rule:
        'Body weight shows a 7-day average, so the weekend-to-weekday swing '
        'evens out.',
    source: 'Turicchi et al., PLoS One 2020',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC7192384/',
    sections: [18],
  ),
  (
    group: ScienceGroup.bodyWeight,
    rule:
        'The streak asks for a meal, water and a weigh-in each day; logging '
        'food and weight goes with more weight lost.',
    source: 'Burke et al., J Am Diet Assoc 2011',
    url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC3268700/',
    sections: [25],
  ),
];
