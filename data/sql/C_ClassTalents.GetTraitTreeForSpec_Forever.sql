SELECT sxt.TraitTreeID AS treeId
FROM ChrSpecialization AS spec
INNER JOIN
  SkillRaceClassInfo AS srci
  ON (srci.ClassMask & (1 << (spec.ClassID - 1))) != 0
INNER JOIN SkillLineXTraitTree AS sxt ON srci.SkillID = sxt.SkillLineID
WHERE
  spec.ID = ?1
