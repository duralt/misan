"""Referencia de la regla «un solo pago por persona» (v2). Sin datos reales.
deudas: lo que debe cada pagador, YA ordenado (mayor a menor; empates por nombre, id).
netos:  lo que le falta a cada cobrador, YA ordenado igual.
Devuelve (plan, pasos, exacto): plan[i] = lista de (indice_cobrador, monto)."""
LIMITE = 5000

def voraz(deudas, netos):
    falta = list(netos); k = 0; plan = []
    for d in deudas:
        resto = d; tro = []
        while resto > 0 and k < len(falta):
            t = min(resto, falta[k]); tro.append((k, t)); resto -= t; falta[k] -= t
            if falta[k] == 0: k += 1
        plan.append(tro)
    return plan

def un_pago(deudas, netos, limite=LIMITE):
    n, m = len(deudas), len(netos)
    if n == 0 or m == 0 or sum(deudas) != sum(netos):
        return voraz(deudas, netos), 0, False
    asig = [-1] * n; falta = list(netos); desde = [0] * (n + 1)
    i = 0; pasos = 0
    while i < n:
        puesto = False
        j = desde[i]
        if i > 0 and deudas[i] == deudas[i - 1] and j < asig[i - 1]:
            j = asig[i - 1]            # pagadores iguales: nunca a un cobrador anterior al del gemelo
        while j < m:
            pasos += 1
            if pasos > limite:
                return voraz(deudas, netos), pasos, False
            if falta[j] >= deudas[i] and not any(falta[x] == falta[j] for x in range(j)):
                asig[i] = j; falta[j] -= deudas[i]; desde[i] = j + 1
                i += 1; desde[i] = 0; puesto = True
                break
            j += 1
        if not puesto:
            i -= 1
            if i < 0:
                return voraz(deudas, netos), pasos, False
            falta[asig[i]] += deudas[i]; asig[i] = -1
    return [[(asig[i], deudas[i])] for i in range(n)], pasos, True

def primero_lex(deudas, netos):
    """Fuerza bruta: primera asignación exacta en orden lexicográfico (para comprobar)."""
    n, m = len(deudas), len(netos); falta = list(netos); asig = []
    def baja(i):
        if i == n: return True
        for j in range(m):
            if falta[j] >= deudas[i]:
                falta[j] -= deudas[i]; asig.append(j)
                if baja(i + 1): return True
                asig.pop(); falta[j] += deudas[i]
        return False
    return list(asig) if baja(0) else None

if __name__ == '__main__':
    import random
    random.seed(7); peor = 0; exactos = imposibles = cortados = 0
    for caso in range(4000):
        m = random.randint(1, 4); n = random.randint(1, 9)
        deudas = sorted([random.randint(1, 5) for _ in range(n)], reverse=True)
        tot = sum(deudas)
        if m > tot: m = tot
        cortes = sorted(random.sample(range(1, tot), m - 1)) if m > 1 else []
        netos = sorted([b - a for a, b in zip([0] + cortes, cortes + [tot])], reverse=True)
        plan, pasos, ok = un_pago(deudas, netos, limite=10**9)
        lex = primero_lex(deudas, netos)
        assert ok == (lex is not None), (deudas, netos)
        if ok:
            assert [p[0][0] for p in plan] == lex, (deudas, netos, plan, lex); exactos += 1
        else:
            imposibles += 1
        # cuadra siempre
        rec = [0] * len(netos)
        for i, tro in enumerate(plan):
            assert sum(t for _, t in tro) == deudas[i]
            for k, t in tro: rec[k] += t
        assert rec == netos
        peor = max(peor, pasos)
    print('chicos: exactos', exactos, 'imposibles', imposibles, 'peor pasos', peor)
    # grandes: tamaño de san real (hasta 120 pagadores, 10 cobradores)
    peor = 0; cort = 0; ex = 0
    for caso in range(3000):
        n = random.randint(10, 120); m = random.randint(2, 10)
        deudas = sorted([random.choice([1,1,1,1,2,2,3,4,5,10]) for _ in range(n)], reverse=True)
        tot = sum(deudas); m = min(m, tot)
        cortes = sorted(random.sample(range(1, tot), m - 1))
        netos = sorted([b - a for a, b in zip([0] + cortes, cortes + [tot])], reverse=True)
        plan, pasos, ok = un_pago(deudas, netos)
        peor = max(peor, pasos); ex += ok; cort += (pasos > LIMITE)
    print('grandes: exactos', ex, 'de 3000 | cortados por límite', cort, '| peor pasos', peor)
