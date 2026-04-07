const mongoose = require('mongoose');
const QuestionSchema = new mongoose.Schema({ question:{type:String,required:true}, type:{type:String,enum:['mcq','true_false'],default:'mcq'}, options:[String], correctAnswer:{type:Number,default:0}, points:{type:Number,default:1} });
const LessonSchema = new mongoose.Schema({ title:{type:String,default:'Untitled Lesson'}, type:{type:String,enum:['video','document','link','text','quiz','assessment'],default:'text'}, content:String, questions:[QuestionSchema], duration:{type:Number,default:0}, passingPercentage:{type:Number,default:70,min:0,max:100}, maxAttempts:{type:Number,default:0}, timeLimit:{type:Number,default:0}, order:{type:Number,default:0} });
const ModuleSchema = new mongoose.Schema({ title:{type:String,default:'Untitled Module'}, description:String, lessons:[LessonSchema], order:{type:Number,default:0} });
const AppealSchema = new mongoose.Schema({ status:{type:String,enum:['none','pending','approved','rejected','resolved'],default:'none'}, reason:String, date:Date, reviewedBy:{type:mongoose.Schema.Types.ObjectId,ref:'User'}, reviewedAt:Date, comment:String });
const EnrollmentSchema = new mongoose.Schema({
  userId:{type:mongoose.Schema.Types.ObjectId,ref:'User',required:true},
  enrolledAt:{type:Date,default:Date.now}, progress:{type:Number,default:0,min:0,max:100},
  completedLessons:[{type:String}], completed:{type:Boolean,default:false}, completedAt:Date,
  certificateIssued:{type:Boolean,default:false}, deadline:{type:Date,default:null},
  isMandatory:{type:Boolean,default:false}, remindersSent:[{type:String,enum:['3day','1day']}],
  enrolledBy:{type:mongoose.Schema.Types.ObjectId,ref:'User',default:null},
  quizResults:[{ lessonId:String, attempts:[{score:Number,totalPoints:Number,percentage:Number,passed:Boolean,date:{type:Date,default:Date.now}}], bestScore:{type:Number,default:0}, isPassed:{type:Boolean,default:false}, appeal:AppealSchema }],
  assessmentResults:[{ lessonId:String, submissionFile:String, submissionDate:{type:Date,default:Date.now}, score:Number, isPassed:{type:Boolean,default:false}, feedback:String, status:{type:String,enum:['submitted','graded','failed','passed','approved_for_resubmission'],default:'submitted'}, appeal:AppealSchema }]
});
const CourseSchema = new mongoose.Schema({
  title:{type:String,required:true,trim:true,maxlength:100}, description:{type:String,required:true,maxlength:2000},
  thumbnail:{type:String,default:null}, category:{type:String,default:'General'}, tags:[String],
  difficulty:{type:String,enum:['beginner','intermediate','advanced'],default:'beginner'}, duration:{type:Number,default:0},
  modules:[ModuleSchema], enrollments:[EnrollmentSchema], status:{type:String,enum:['draft','published','archived'],default:'draft'},
  createdBy:{type:mongoose.Schema.Types.ObjectId,ref:'User',required:true}, organizationId:{type:mongoose.Schema.Types.ObjectId,ref:'Organization'},
  passingScore:{type:Number,default:70,min:0,max:100}, certificateEnabled:{type:Boolean,default:true},
  recommendedArticles:[{type:mongoose.Schema.Types.ObjectId,ref:'Article'}], createdAt:{type:Date,default:Date.now}, updatedAt:{type:Date,default:Date.now}
});
CourseSchema.pre('save', function(){ this.updatedAt=Date.now(); });
CourseSchema.methods.getEnrollment = function(userId){ return this.enrollments.find(e=>e.userId.toString()===userId.toString()); };
CourseSchema.virtual('totalLessons').get(function(){ let c=0; this.modules.forEach(m=>c+=m.lessons.length); return c; });
CourseSchema.virtual('enrolledCount').get(function(){ return this.enrollments.length; });
module.exports = mongoose.model('Course', CourseSchema);
