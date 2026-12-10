import { MascotSays } from '../../components/ui/GameBits';
import { RulesContent } from './RulesContent';

export function RulesScreen() {
  return (
    <main className="screen screen--nav">
      <h1 className="page-title">Comment jouer</h1>
      <MascotSays expression="wink">Lis bien. Je ne répéterai pas… enfin si, autant que tu veux.</MascotSays>
      <RulesContent />
    </main>
  );
}
