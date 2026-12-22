"""Bake the original Runes material bank. Requires Python 3 + NumPy.
Run this file to rebuild the PCM atlas and the five elemental stems.
Pass --audition PATH for the individual effects and a listening index.
No synthesis, file decoding or randomness is needed on the gameplay thread.
"""
from pathlib import Path
import argparse
import json
import wave
import zlib

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
AUDIO = ROOT / 'resources/audio/ritual'
RATE = 32000
TAU = 2 * np.pi
# Material -> cue -> (body frequency, length in ms, gesture). The bank is
# deliberately pitched below the five notes, leaving space for the melody.
GROUPS = {
    'stone': {
        'drag_start': (153, 174, 'lift'), 'drop_success': (118, 248, 'place'),
        'drop_fail': (94, 205, 'mute'), 'purchase_success': (139, 339, 'place'),
        'rune_destroy': (97, 385, 'crack'), 'rune_swap': (132, 325, 'double'),
        'rune_fuse': (101, 481, 'double'), 'rune_shift': (122, 251, 'lift'),
        'petrify_set': (91, 485, 'place'), 'petrify_break': (115, 474, 'crack'),
        'stone_resist': (98, 280, 'mute'), 'read_earth': (108, 205, 'place'),
    },
    'wood': {
        'purchase_fail': (105, 242, 'mute'), 'bag_full': (125, 225, 'double'),
        'condition_miss': (170, 133, 'mute'),
    },
    'machine': {
        'rotate': (199, 134, 'tooth'), 'socket_ready': (167, 147, 'tooth'),
        'socket_open': (95, 428, 'ratchet'), 'socket_crack': (112, 348, 'jam'),
        'modifier_fit': (140, 261, 'lock'), 'modifier_release': (167, 222, 'release'),
        'purchase_piece': (113, 405, 'ratchet'), 'purchase_modifier': (133, 420, 'lock'),
        'mount_reject': (100, 233, 'jam'), 'machine_awake': (81, 501, 'ratchet'),
        'level_reset': (115, 398, 'ratchet'), 'overclock': (74, 790, 'flywheel'),
        'lift_gear': (163, 155, 'release'), 'set_gear': (110, 193, 'lock'),
    },
    'water': {
        'reroll': (163, 789, 'wash'), 'offer_emerge': (254, 281, 'surface'),
        'sell_item': (178, 421, 'sink'), 'water_ring': (289, 237, 'surface'),
        'water_in': (154, 588, 'wash'), 'water_out': (132, 456, 'sink'),
        'read_water': (242, 170, 'surface'),
    },
    'ritual': {'battle_start': (63, 760, 'pulse'), 'blood_drip': (127, 338, 'drop')},
    'heat': {
        'heat_ignite': (91, 336, 'fire'), 'heat_rise': (112, 347, 'valve'),
        'heat_bonus': (140, 290, 'iron'), 'heat_release': (116, 369, 'vent'),
        'heat_store': (84, 328, 'iron'), 'oil_burn': (107, 394, 'fire'),
        'read_fire': (93, 201, 'fire'),
    },
    'paper': {
        'turn_page': (166, 269, 'leaf'), 'practice_open': (144, 380, 'leaves'),
        'objective_ink': (187, 196, 'ink'), 'lesson_reset': (131, 280, 'rub'),
        'ledger_open': (109, 392, 'leaves'), 'run_close': (94, 365, 'cover'),
        'folio_shift': (192, 187, 'leaf'), 'nib_touch': (242, 104, 'nib'),
    },
    'aether': {
        'seal': (147, 612, 'fold'), 'purchase_relic': (146.83, 823, 'halo'),
        'relic_activate': (164.815, 655, 'halo'), 'relic_fit': (130.815, 481, 'fold'),
        'relic_release': (146.83, 413, 'away'), 'lift_relic': (164.815, 237, 'away'),
        'set_relic': (130.815, 243, 'fold'), 'rune_create': (196, 424, 'bloom'),
        'infinite_loop': (87.31, 648, 'shadow'), 'mana_gain': (129, 600, 'powder'),
        'mana_spent': (95, 360, 'slide'), 'chamber_wake': (73.415, 1190, 'halo'),
        'run_open': (98, 718, 'hollow'), 'practice_free': (130.815, 578, 'away'),
        'level_clear': (146.83, 722, 'halo'), 'level_loss': (82.41, 874, 'shadow'),
        'run_won': (98, 1280, 'hollow'), 'rare_offer': (164.815, 445, 'halo'),
        'interest_band': (196, 265, 'fold'), 'interest_paid': (146.83, 468, 'hollow'),
        'residue_set': (220, 337, 'bloom'), 'residue_take': (196, 279, 'away'),
        'anomaly_set': (130.815, 461, 'shadow'), 'anomaly_take': (62, 680, 'fracture'),
        'anomaly_clear': (164.815, 417, 'away'), 'soul_release': (220, 585, 'away'),
        'soul_take': (146.83, 438, 'fold'), 'read_air': (196, 214, 'wind'),
        'read_soul': (220, 255, 'wind'), 'read_back': (164.815, 239, 'away'),
        'mark_restore': (146.83, 348, 'bloom'), 'charge_shift': (196, 294, 'fold'),
        'rune_copy': (146.83, 407, 'twin'), 'rune_rebirth': (164.815, 626, 'bloom'),
    },
}
NOTES = {'fire': 261.63, 'water': 293.66, 'earth': 329.63, 'air': 392., 'spirit': 440.}


# Lower the physical resonators at synthesis time, independently of the gesture
# duration and of the slight playback variation. Keep the pentatonic scale intact.
# Entries are (semitones, fraction of authored time).
DAMPING = {
    'stone': (-2.0, .78), 'wood': (-1.5, .80), 'machine': (-1.8, .81),
    'water': (-1.5, .85), 'ritual': (-1.0, .91), 'heat': (-1.5, .82),
    'paper': (-1.5, .86), 'aether': (0., .82),
}


class Voice:
    def __init__(self, name, ms):
        self.rng = np.random.default_rng(zlib.crc32(name.encode()))
        self.s = ms / 1000
        self.t = np.arange(round(self.s * RATE)) / RATE
        self.out = np.zeros_like(self.t)

    def noise(self, lo, hi):
        # Band-limited stochastic grain. A soft filter avoids ringing at cutoffs.
        freq = np.fft.rfftfreq(len(self.t), 1/RATE)
        mask = 1 / np.sqrt((1+(lo/np.maximum(freq, 1))**4)*(1+(freq/hi)**6))
        v = np.fft.irfft(np.fft.rfft(self.rng.normal(size=len(self.t))) * mask, len(self.t))
        return v / (v.std()+1e-9)

    def env(self, onset, attack, decay):
        t = np.maximum(0, self.t-onset)
        return (1-np.exp(-t/attack))*np.exp(-t/decay)

    def strike(self, at, root, level, resonances, life=.07, attack=.001):
        t = np.maximum(0, self.t-at)
        for ratio, gain, sustain in resonances:
            phase = TAU*root*ratio*(t+.00022*(1-np.exp(-t/.004)))
            self.out += level*gain*np.sin(phase)*self.env(at, attack, life*sustain)

    def stone(self, f, kind, wood=False):
        # A short, irregular contact followed by the body of the slab. The
        # larger mass outlasts the high chips, with no reflected second tap.
        modes = [(1,1,.95),(1.49,.48,.72),(2.31,.33,.47),(3.91,.18,.22),(7.39,.09,.16)]
        if wood:
            modes = [(1,1,1),(2.68,.38,.55),(4.45,.19,.24)]
        grit = self.noise(320 if wood else 450, 2050 if wood else 3090)
        body = self.noise(75,345)
        at = self.s*.115 if kind in ('lift','place') else .002
        self.strike(at, f, .84, modes, .029 if kind=='mute' else .041)
        self.out += .44*body*self.env(at,.001,.028)
        self.out += .31*grit*self.env(at,.0003,.009)
        if kind == 'double':
            self.strike(self.s*.39, f*.83, .73, modes, .033)
            self.out += .18*grit*self.env(self.s*.39,.0006,.008)
        for _ in range(9 if kind=='crack' else 4):
            onset = self.rng.uniform(.002, self.s*(.61 if kind=='crack' else .32))
            self.out += grit*self.rng.uniform(.065,.21)*self.env(onset,.00035,.004)
            self.strike(onset, f*self.rng.uniform(1.4,3.2), .17, modes[:3], .011)
        if kind in ('lift','mute'):
            scratch = .65 + .35*np.sin(38*self.t + 4*self.noise(4,22))
            self.out += .32*grit*scratch*self.env(0,.006,.034)

    def machine(self, f, kind):
        # A cast housing rings behind a worn escapement and staggered catches.
        modes = [(1,1,.86),(2.18,.44,.55),(3.76,.32,.52),(5.97,.15,.43),(9.8,.09,.22)]
        count = {'tooth':1, 'lock':2, 'release':2, 'ratchet':4, 'jam':3, 'flywheel':8}[kind]
        grit = self.noise(440,3650)
        for i in range(count):
            a = i/max(1,count-1)
            at = .004 + self.s*(.61 if count>2 else .30)*(a**1.42 if kind!='flywheel' else a**.71)
            weight = 1 if i==count-1 else .56
            self.strike(at, f*(1.31-.33*a), weight, modes, .048 if kind!='jam' else .024)
            self.out += grit*.33*weight*self.env(at,.0004,.008)
            self.out += .17*weight*self.noise(95,530)*self.env(at,.001,.027)
        self.out += self.noise(68,310)*self.env(.002,.012,self.s*.26)*.30
        if kind in ('flywheel','ratchet','release'):
            self.out += .29*np.sin(TAU*(f*self.t*.62+43*self.t**2))*self.env(0,.016,self.s*.27)
        if kind=='flywheel':
            self.out += .23*self.noise(1200,3900)*self.env(self.s*.42,.028,.107)

    def water(self, f, kind):
        splash = self.noise(129,990)
        self.out += .29*splash*self.env(.003,.018,self.s*.21)
        self.out += .12*self.noise(680,2850)*self.env(.012,.022,self.s*.21)
        n = 15 if kind=='wash' else (6 if kind=='sink' else 3)
        for i in range(n):
            at = self.s*.66*(i/n)**1.3
            t = np.maximum(0,self.t-at)
            freq = f*self.rng.uniform(.63,1.97)
            sweep = self.rng.uniform(.14,.30) * (-1 if kind=='sink' else 1)
            phase = TAU*freq*(t+sweep*(t-.024*(1-np.exp(-t/.024))))
            self.out += (.48 if i else .87)*np.sin(phase)*self.env(at,.0015,.020)
            self.out += .09*np.sin(phase*1.93)*self.env(at,.002,.015)
        if kind=='wash':
            self.out += .27*self.noise(74,540)*np.sin(np.pi*self.t/self.s)**2

    def ritual(self, f, kind):
        if kind=='drop':
            self.water(f,'sink')
            self.strike(.018,70,.67,[(1,1,1),(2.1,.35,.62)],.075)
            return
        # A valve closes twice. Each impact compresses a membrane then drains away.
        for at,weight in [(.006,1),(.19,.61),(.48,.26)]:
            t = np.maximum(0,self.t-at)
            ph = TAU*f*(t+.016*(1-np.exp(-t/.021)))
            self.out += weight*(np.sin(ph)+.42*np.sin(2.02*ph))*self.env(at,.002,.052)
            self.out += .23*weight*self.noise(66,330)*self.env(at,.002,.057)
        self.strike(.016,117,.51,[(1,.8,1),(1.81,.54,.46),(3.8,.26,.27)],.058)
        self.out += .08*self.noise(260,1100)*self.env(.072,.016,.075)
        self.out += .145*np.sin(TAU*(162*self.t-64*self.t**2))*self.env(.071,.005,.077)

    def heat(self, f, kind):
        # Gas rushing through a hot throat, with scattered embers or a valve close.
        attack = .006 if kind=='fire' else .019
        pressure = self.env(0,attack,self.s*.22)
        self.out += (.54*self.noise(48,210)+.145*self.noise(520,2900))*pressure
        self.out += .39*np.sin(TAU*f*(self.t+.21*self.t**2))*pressure
        if kind=='fire':
            dust = self.noise(1350,5300)
            for _ in range(10):
                self.out += .35*dust*self.env(self.rng.uniform(0,self.s*.76),.0003,.003)
        else:
            if kind=='vent':
                self.out += .28*self.noise(1300,4350)*self.env(.031,.039,.108)
            self.strike(self.s*.28,f,.48,[(1,1,1),(2.71,.36,.72),(5.25,.24,.63)],.037)

    def paper(self, f, kind):
        grain = self.noise(380,3780)
        # Rustling stock, rubbing leather and scratchy ink have no melodic second hit.
        if kind in ('ink','nib','rub'):
            scratch = np.clip(.78+.19*self.noise(17,43),.1,1.2)
            self.out += .3*scratch*grain*np.sin(np.pi*self.t/self.s)**1.35
            if kind=='rub':
                self.out += .39*self.noise(220,790)*np.sin(2*np.pi*self.t/self.s)**2
            self.strike(.002,f,.33,[(1,.6,1),(3.52,.24,.8)],.014)
            return
        for at in ([.002,.047,.086] if kind=='leaves' else [.004]):
            self.out += .3*grain*self.env(at,.018,.035)
            self.out += .36*self.noise(105,790)*self.env(at,.014,.048)
            self.out += .18*grain*self.env(at+.083,.002,.009)
        if kind in ('leaves','cover'):
            self.strike(self.s*.57,f,.8,[(1,1,1),(1.93,.39,.6),(3.1,.14,.3)],.051)
            self.out += .31*self.noise(72,730)*self.env(self.s*.57,.001,.027)

    def aether(self, f, kind):
        # Bowed porcelain, quiet breath and two drifting sidebands. The chamber
        # contributes a dark fifth instead of a bright ascending major triad.
        s,t = self.s,self.t
        env = self.env(0,.008,s*.22)
        drift = .036*np.sin(TAU*2.4*t)
        low = .5 if f >= 118 else 1
        phases = [(1,.78),(.996,.12),(1.005,.10),(1.501,.12),(2.001,.11),(3.013,.035)]
        for ratio,amp in phases:
            self.out += amp*np.sin(TAU*f*t*ratio+drift*ratio)*env
        self.out += .59*np.sin(TAU*f*low*t)*self.env(.002,.009,s*.24)
        self.out += .15*self.noise(85,510)*self.env(.001,.002,.022)
        self.out += .052*self.noise(115,1350)*self.env(.003,.025,s*.29)
        if kind in ('halo','bloom','hollow'):
            self.out += .19*np.sin(TAU*f*1.499*t)*np.sin(np.pi*t/s)**2 * np.exp(-t/s)
        if kind=='twin':
            self.out += .95*np.sin(TAU*f*t)*self.env(s*.36,.007,s*.24)
        if kind=='shadow':
            self.out += .7*np.sin(TAU*(f*1.043*t-9*t*t))*self.env(.012,.016,s*.32)
        if kind=='away':
            self.out += .27*self.noise(430,2300)*self.env(.021,.014,s*.17)
        if kind=='wind':
            self.out = self.out*.28 + .39*self.noise(191,1210)*np.sin(np.pi*t/s)**2
        if kind=='fold':
            self.strike(.01,f,.55,[(1.5,.63,1),(2,.45,.89)],.04)
        if kind=='hollow':
            self.strike(s*.28,f,.3,[(1,1,1),(2,.45,.89)],s*.22)
            self.strike(s*.54,f*.749,.34,[(1,1,1),(2,.45,.89)],s*.21)

    def elemental(self, f, kind):
        # Keep each note at the original pitch. A soft sub-octave, wind noise,
        # inharmonic halo and a single early reflection describe its material.
        t = self.t
        colour = {'fire':(.19,.19,.10), 'water':(.13,.13,.045),
                  'earth':(.36,.13,.04), 'air':(.14,.10,.042), 'spirit':(.13,.19,.066)}[kind]
        env = self.env(0,.006,.32)
        drift = .073*np.sin(TAU*2.1*t) * (1-np.exp(-t/.17))
        ph = TAU*f*t+drift
        self.out += (np.sin(ph)+(colour[0]+.17)*np.sin(.5*ph))*env
        self.out += colour[1]*np.sin(1.998*ph)*self.env(.003,.016,.245)
        self.out += colour[2]*np.sin(3.017*ph)*self.env(0,.005,.18)
        self.out += .13*(np.sin(1.004*ph)+.7*np.sin(.995*ph))*self.env(.004,.028,.35)
        air = .11 if kind=='air' else .046
        self.out += air*self.noise(160,1830)*self.env(.004,.012,.30)
        if kind=='spirit':
            self.out += .21*np.sin(2.004*ph)*self.env(.021,.058,.30)
        if kind=='water':
            self.out += .12*np.sin(2*ph+.3*np.sin(17*t))*self.env(.021,.006,.17)
        if kind=='fire':
            self.out += .032*self.noise(1250,3400)*self.env(.001,.004,.128)
        if kind=='earth':
            self.out += .098*self.noise(80,375)*self.env(.001,.004,.1)

    def pouch(self, cue, variant='B'):
        # Only the two supplied recordings. The shape of each sound follows
        # the movement of the powder, the light and the breaks in the debit.
        t = self.t
        def layer(name, start, speed, times, gains):
            path = Path(__file__).with_name('foley_sources') / (name+'.wav')
            with wave.open(str(path), 'rb') as wav:
                assert (wav.getnchannels(), wav.getsampwidth(), wav.getframerate()) == (1,2,RATE)
                x = np.frombuffer(wav.readframes(wav.getnframes()),'<i2') / 32768.
            fragment = np.interp((start+t*speed)*RATE,np.arange(len(x)),x,left=0,right=0)
            rms = np.sqrt(np.mean(fragment**2))
            return fragment * np.interp(t,times,gains) / max(rms,1e-8)

        if cue == 'mana_gain':
            dust = layer('powder',0,.78,[0,.036,.14,.29,.46,.54],[.5,1,.81,.53,.15,0])
            light = layer('shimmer',0,.86,[0,.046,.135,.25,.42,.6],[0,0,.64,.57,.32,0])
        elif cue == 'mana_spent':
            dust = layer('powder',1.187,.84,[0,.039,.11,.22,.36],[.55,1,.85,.27,0])
            light = layer('shimmer',2.84,.85,[0,.025,.124,.29],[.15,.49,.27,0])
        elif cue == 'anomaly_take':
            # Only the two recorded materials. Pitch comes from moving through
            # the shimmer at different rates. No oscillator or added noise.
            def bend(start, speeds, points):
                rate = np.interp(t,points,speeds)
                offset = np.cumsum(rate)/RATE
                return layer('shimmer',start+offset,0,[0,self.s],[1,1])

            def cuts(depth):
                gate = np.ones_like(t)
                for end, resume in ((.067,.10),(.173,.225),(.324,.375),(.438,.475),(.508,.542)):
                    gate *= np.interp(t,[end-.004,end,resume-.003,resume+.003],[1,depth,depth,1])
                return gate

            if variant == 'A':
                # A minor second opens up while both voices sink.
                times = [0,.11,.27,.45,.68]
                speed = np.array([-.183,-.164,-.132,-.086,-.069])
                first = bend(1.515,speed,times)
                second = bend(1.515,speed*2**(np.array([.38,.82,1,1.16,1.1])/12),times)
                light = (.72*first+.68*second)*np.interp(t,times,[.41,.85,1,.45,0])
                dust = layer('powder',1.74,-.42,times,[.3,.33,.55,.18,0])
                light *= cuts(.56)
            elif variant == 'B':
                # A tritone breaks into clipped, displaced slices with each tear.
                times = [0,.067,.1,.173,.225,.324,.375,.438,.475,.508,.68]
                speed = np.array([-.104,-.098,-.131,-.126,-.105,-.084,-.075,-.078,-.056,-.051,-.036])
                low = bend(2.301,speed,times)
                high = bend(2.301,speed*2**(6/12),times)
                clash = bend(.649,speed*2**(1/12),times)
                light = (.75*low+.61*high+.52*clash)*cuts(.055)
                light *= np.interp(t,[0,.047,.262,.364,.492,.625],[.68,.91,1,.79,.52,0])
                dust = layer('powder',1.43,-.31,[0,.08,.28,.51,.61],[.42,.25,.53,.12,0])*cuts(.18)
            elif variant == 'C':
                # Counter-motion. One strand collapses as the other tightens,
                # leaving a low beating pair beneath the last cut.
                times = [0,.09,.24,.315,.4,.68]
                fall = bend(1.47,[-.139,-.11,-.059,-.042,-.035,-.026],times)
                rise = bend(1.47,[-.041,-.050,-.070,-.081,-.087,-.092],times)
                deep = bend(1.47,[-.049,-.045,-.041,-.039,-.033,-.029],times)
                light = (.78*fall+.77*deep+.55*rise)*np.interp(t,times,[.41,.76,.96,1,.58,0])
                light *= cuts(.31)
                dust = layer('powder',1.71,-.19,times,[.19,.29,.32,.51,.19,0])
            else:
                raise ValueError(variant)
        else:
            raise ValueError(cue)
        # Tame single grain peaks before matching the three playback levels.
        self.out = np.tanh((dust + light) / 2.55)

    def pcm(self, level, room=False):
        # Only magical voices retain a single quiet early reflection.
        if room:
            offset = round(.024*RATE)
            self.out[offset:] += .037*self.out[:-offset].copy()
        self.out -= np.mean(self.out)
        self.out *= np.clip(self.t/.002,0,1)*np.clip((self.s-self.t)/min(.074,self.s*.19),0,1)**1.4
        # Normalize by the loudest 40 ms rather than making long tails too loud.
        blocks = np.array_split(self.out,max(1,round(self.s/.04)))
        rms = max(np.mean(b*b)**.5 for b in blocks)
        v = self.out * min(level/rms,.63/np.max(np.abs(self.out)))
        return np.round(v*32767).astype('<i2').tobytes()


def write(path, data):
    with wave.open(str(path),'wb') as wav:
        wav.setparams((1,2,RATE,0,'NONE','not compressed'))
        wav.writeframes(data)


def bake(audition):
    AUDIO.mkdir(parents=True,exist_ok=True)
    if audition:
        audition.mkdir(parents=True,exist_ok=True)
    atlas = bytearray()
    index, mapping = {}, []
    for group, cues in GROUPS.items():
        for key,(root,ms,gesture) in cues.items():
            semitones, duration = DAMPING[group]
            root *= 2**(semitones/12)
            ms = round(ms*duration)
            ms = {'mana_gain':600, 'mana_spent':360, 'anomaly_take':680}.get(key,ms)
            voice = Voice(key,ms)
            if key in ('mana_gain','mana_spent','anomaly_take'):
                voice.pouch(key)
            elif group=='wood':
                voice.stone(root,gesture,True)
            else:
                getattr(voice,group)(root,gesture)
            db = {'paper':.105, 'ritual':.175, 'heat':.136, 'stone':.134, 'water':.135}.get(group,.128)
            db = {'mana_gain':.136,'mana_spent':.135,'anomaly_take':.135}.get(key,db)
            data = voice.pcm(db, room=group=='aether' and key not in ('mana_gain','mana_spent','anomaly_take'))
            assert key not in index
            start = len(atlas)
            atlas.extend(data)
            index[key] = {'material':group,'ms':ms,'gesture':gesture}
            mapping.append(f'\t&"{key}": Vector2i({start}, {len(atlas)}),')
            if audition:
                write(audition/(key+'.wav'),data)
    write(AUDIO/'actions.wav',atlas)
    for key,hz in NOTES.items():
        v = Voice(key,1230)
        v.elemental(hz,key)
        data = v.pcm(.163, room=True)
        write(AUDIO/(key+'.wav'),data)
        if audition:
            write(audition/('note_'+key+'.wav'),data)
            index['note_'+key]={'material':'symphony','hz':hz,'ms':round(v.s*1000)}
    if audition:
        (audition/'index.json').write_text(json.dumps(index,indent=2),encoding='utf8')
    script = Path(__file__).with_name('runic_foley.gd')
    head, tail = script.read_text(encoding='utf8').split('# End PCM index')
    head = head.split('# Begin PCM index')[0]
    script.write_text(head+'# Begin PCM index\n'+'\n'.join(mapping)+'\n# End PCM index'+tail,encoding='utf8')
    print(len(mapping),'material cues,',len(NOTES),'notes,',len(atlas),'PCM bytes')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--audition',type=Path)
    bake(parser.parse_args().audition)

