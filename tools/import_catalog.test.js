'use strict';

const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const { validateCatalog, planImport } = require('./import_catalog');

const valid = (overrides = {}) => ({
  id: 'supino-reto',
  name: 'Supino reto',
  nameEn: 'Bench Press',
  muscle: 'Peito',
  primaryMuscle: 'Peitoral maior',
  highActivationMuscles: ['Tríceps'],
  secondaryMuscles: [],
  lateralities: ['bilateral'],
  ...overrides,
});

const fieldsOf = ({ id, ...fields }) => fields;

test('a lista oficial é válida e tem 59 exercícios', () => {
  const file = path.join(__dirname, 'exercises.json');
  const catalog = JSON.parse(fs.readFileSync(file, 'utf8'));

  assert.doesNotThrow(() => validateCatalog(catalog));
  assert.strictEqual(catalog.length, 59);
});

test('recusa modo de execução ausente, desconhecido ou repetido', () => {
  for (const lateralities of [undefined, [], ['lateral'], ['bilateral', 'bilateral']]) {
    assert.throws(() => validateCatalog([valid({ lateralities })]), /lateralities/);
  }
  assert.doesNotThrow(() =>
    validateCatalog([valid({ lateralities: ['unilateral', 'bilateral'] })]),
  );
});

test('recusa lista de equipamentos incompleta ou repetida', () => {
  const tBar = { id: 't-bar', name: 'Cavalinho' };
  const machine = { id: 'machine', name: 'Serrote' };

  for (const equipmentVariants of [[], [tBar], [tBar, tBar], [tBar, { id: 'machine' }]]) {
    assert.throws(() => validateCatalog([valid({ equipmentVariants })]), /equipmentVariants/);
  }
  assert.doesNotThrow(() => validateCatalog([valid({ equipmentVariants: [tBar, machine] })]));
});

test('adiciona o que ainda não existe', () => {
  const plan = planImport([valid()], new Map());

  assert.deepStrictEqual(plan.toAdd.map((e) => e.id), ['supino-reto']);
  assert.strictEqual(plan.toUpdate.length, 0);
});

test('ignora exercício igual, mesmo com as chaves em outra ordem', () => {
  const { name, ...rest } = fieldsOf(valid());
  const existing = new Map([['supino-reto', { ...rest, name }]]);

  const plan = planImport([valid()], existing);

  assert.deepStrictEqual(plan.unchanged, ['supino-reto']);
  assert.strictEqual(plan.toAdd.length + plan.toUpdate.length, 0);
});

test('atualiza exercício alterado', () => {
  const existing = new Map([['supino-reto', fieldsOf(valid({ name: 'Antigo' }))]]);

  const plan = planImport([valid()], existing);

  assert.deepStrictEqual(plan.toUpdate.map((e) => e.id), ['supino-reto']);
});

test('atualiza quando um campo saiu da lista oficial', () => {
  const existing = new Map([['supino-reto', { ...fieldsOf(valid()), equipment: 'Barra' }]]);

  const plan = planImport([valid()], existing);

  assert.strictEqual(plan.toUpdate.length, 1);
  assert.strictEqual('equipment' in plan.toUpdate[0].fields, false);
});

test('adiciona só o exercício novo em uma nova importação', () => {
  const existing = new Map([['supino-reto', fieldsOf(valid())]]);
  const plan = planImport([valid(), valid({ id: 'remada-curvada' })], existing);

  assert.deepStrictEqual(plan.toAdd.map((e) => e.id), ['remada-curvada']);
  assert.deepStrictEqual(plan.unchanged, ['supino-reto']);
});

test('apenas avisa sobre exercício que saiu da lista', () => {
  const existing = new Map([['antigo', fieldsOf(valid())]]);

  const plan = planImport([valid()], existing);

  assert.deepStrictEqual(plan.onlyInFirestore, ['antigo']);
  assert.deepStrictEqual(plan.toDelete, []);
});

test('com prune, apaga só o que saiu da lista', () => {
  const existing = new Map([
    ['antigo', fieldsOf(valid())],
    ['supino-reto', fieldsOf(valid())],
  ]);

  const plan = planImport([valid()], existing, { prune: true });

  assert.deepStrictEqual(plan.toDelete, ['antigo']);
  assert.deepStrictEqual(plan.unchanged, ['supino-reto']);
});

test('recusa nome em inglês repetido, mesmo com caixa diferente', () => {
  const other = valid({ id: 'supino-2', nameEn: 'BENCH PRESS' });

  assert.throws(() => validateCatalog([valid(), other]), /inglês repetido/);
});

test('recusa identificador repetido ou inválido e campo faltando', () => {
  assert.throws(() => validateCatalog([valid(), valid()]), /Identificador repetido/);
  assert.throws(() => validateCatalog([valid({ id: 'Supino Reto' })]), /inválido/);
  assert.throws(() => validateCatalog([valid({ nameEn: '' })]), /nameEn/);
  assert.throws(() => validateCatalog([]), /vazia/);
});
