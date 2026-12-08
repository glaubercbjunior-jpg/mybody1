# Levar o MYBODY para o Supabase

O que você faz, em ordem. Leva uns 20 minutos. Depois disso eu ligo o app.

---

## Antes: por que vale a pena

Não é "ter um banco de dados" — é resolver três coisas concretas que
hoje atrapalham.

**Foto e PDF param de ser um problema.** O Cloud Storage do Firebase
passou a exigir o plano pago, e desde 3 de fevereiro de 2026 projetos
fora dele perdem acesso ao bucket. Foi por isso que a foto de ferida
acabou espremida dentro do Firestore, reduzida a 640 px e com teto de
700 KB por paciente. O Supabase dá 1 GB de arquivos no plano gratuito.

**O dado fica no Brasil.** O Supabase deixa escolher a região São Paulo,
e o banco, a autenticação e os arquivos ficam todos nela. Para prontuário
de paciente brasileiro isso é bem melhor de defender sob a LGPD do que
dado em servidor fora. (Escolher a região é controle de localização, não
certificado de conformidade — o resto continua sendo responsabilidade
sua.)

**Some a armadilha que te travou semanas.** O Firebase Auth exige
cadastrar o domínio em "Authorized domains", e foi isso que te impediu
de entrar. O Supabase não tem esse passo.

E de quebra vira Postgres de verdade: dá para perguntar "toda creatinina
deste paciente em ordem de data" em SQL, em vez de carregar tudo na
memória e varrer em JavaScript, que é como a análise longitudinal
funciona hoje.

---

## O que o plano gratuito tem — e os dois buracos

| | Gratuito |
|---|---|
| Banco | 500 MB |
| Arquivos | 1 GB |
| Tráfego | 5 GB/mês |
| Usuários | 50.000 |
| Projetos ativos | 2 |

Para um médico com os próprios pacientes, 500 MB é muito. Os buracos são
outros dois, e os dois têm conserto:

**1. O projeto PAUSA depois de 1 semana sem uso.** Nenhum dado se perde,
mas ele precisa ser religado pelo painel, o que leva alguns minutos.
Para um prontuário isso é inaceitável: você abre o app na frente do
paciente depois de dez dias e ele não responde.

*Conserto, de graça:* uma tarefa agendada no GitHub Actions que bate no
banco uma vez por dia. Cinco linhas, custo zero, e o projeto nunca pausa.
Eu escrevo quando chegarmos lá.

**2. Não tem backup automático.** Só nos planos pagos.

*Conserto:* o app já tem "Backup de tudo", que baixa todos os pacientes
num arquivo. Dá para automatizar isso pela mesma tarefa agendada.

Se um dia você quiser backup gerido e nenhuma pausa, o plano Pro é
US$ 25/mês. Com os R$ 1.000 dá uns sete meses — eu não gastaria ainda.

---

## Passo 1 — criar o projeto

1. Entre em **supabase.com** e crie a conta.
2. **New project**.
3. Nome: `mybody`.
4. **Region: South America (São Paulo)** — isto importa, e depois não dá
   para trocar sem migrar o projeto inteiro.
5. Guarde a senha do banco que ele gerar, num gerenciador de senhas. Ela
   não é usada pelo app, mas é a sua chave mestra.

## Passo 2 — criar as tabelas

1. No menu lateral: **SQL Editor** → **New query**.
2. Abra o arquivo `supabase-esquema.sql` deste repositório, copie tudo e
   cole.
3. **Run**.
4. No fim ele devolve uma tabelinha de conferência. **Confirme que todas
   as cinco linhas dizem `rls_ativa = true`.** Se alguma vier `false`,
   pare e me diga: aquela tabela estaria aberta.

## Passo 3 — ligar a entrada por e-mail e senha

1. **Authentication** → **Sign In / Providers**.
2. Deixe **Email** ligado.
3. Em **Authentication → Settings**, decida se quer exigir confirmação
   de e-mail. Para uso só seu, pode desligar e simplificar.

## Passo 4 — me mandar duas coisas

**Settings → API**, e me mande:

- **Project URL** — algo como `https://xxxxxxxx.supabase.co`
- **anon public** — a chave longa marcada como *anon* / *public*

**Pode mandar as duas aqui sem medo.** A chave `anon` é pública por
desenho: ela vai dentro do código do site e qualquer um que abrir a
página consegue lê-la. Quem protege o prontuário é a RLS do passo 2, não
o sigilo da chave.

**O que você NÃO deve mandar, nunca, nem para mim:** a chave
**`service_role`**. Essa ignora toda a RLS e dá acesso a tudo de todos.
Ela só existe para servidor. Se ela vazar, o prontuário inteiro vaza.

---

## Depois disso, o que eu faço

1. Ligo o app no Supabase mantendo o Firebase funcionando em paralelo,
   para você poder voltar atrás se algo der errado.
2. Escrevo a migração: o que está hoje no Firebase e no aparelho sobe
   para as tabelas novas.
3. Tiro o teto da foto — ela passa a ir para o Storage em tamanho
   decente, em vez de 640 px dentro do documento.
4. Escrevo a tarefa agendada que impede a pausa.
5. Só quando tudo isso estiver testado é que o Firebase sai.

---

## Uma coisa que não muda

O modo **"Usar só neste aparelho, sem conta"** continua. Ele não depende
de Supabase nem de Firebase, e é o que te deixou trabalhar quando a
conta estava travada. Vale manter como rede de segurança.
